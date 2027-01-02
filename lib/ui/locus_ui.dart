import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'responsive_utils.dart';

/// Shared Calm Paper UI primitives ensuring consistent spatial rhythm,
/// borderless resting controls, concentric corner radii, and 4-tier optical
/// icon sizing across every Locus screen.

/// Unified 44px desktop / 52px mobile view toolbar with subtle bottom hairline.
class LocusViewToolbar extends StatelessWidget {
  const LocusViewToolbar({
    this.leading,
    this.title,
    this.titleIcon,
    this.center,
    this.trailing = const <Widget>[],
    this.backgroundColor,
    super.key,
  });

  final Widget? leading;
  final String? title;
  final IconData? titleIcon;
  final Widget? center;
  final List<Widget> trailing;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final touch = isTouchLayout(context);
    return Container(
      height: touch ? AppTokens.mobileTopBarHeight : AppTokens.topBarHeight,
      padding: EdgeInsets.symmetric(
        horizontal: touch ? AppTokens.space3 : AppTokens.space4,
      ),
      decoration: BoxDecoration(
        color: backgroundColor ?? AppTokens.surface,
        border: Border(
          bottom: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
        ),
      ),
      child: Row(
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: AppTokens.space2),
          ],
          if (titleIcon != null) ...[
            Icon(
              titleIcon,
              size: AppTokens.iconSm,
              color: AppTokens.inkSecondary,
            ),
            const SizedBox(width: AppTokens.space2),
          ],
          if (title != null)
            Text(
              title!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.ui(
                size: AppTokens.textBody,
                weight: FontWeight.w600,
                color: AppTokens.inkPrimary,
              ),
            ),
          if (center != null) ...[
            if (title != null || titleIcon != null)
              const SizedBox(width: AppTokens.space3),
            Expanded(child: center!),
          ] else
            const Spacer(),
          if (trailing.isNotEmpty) ...[
            const SizedBox(width: AppTokens.space2),
            ...trailing,
          ],
        ],
      ),
    );
  }
}

/// Borderless-at-rest icon button with soft hover well and active accent state.
class LocusIconButton extends StatelessWidget {
  const LocusIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
    this.destructive = false,
    this.compact = false,
    this.showDot = false,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool active;
  final bool destructive;
  final bool compact;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    final touch = isTouchLayout(context);
    final enabled = onPressed != null;
    final boxSize = touch ? kMinTouchTarget : (compact ? 28.0 : 32.0);
    final iconSize = touch
        ? AppTokens.iconMd
        : (compact ? AppTokens.iconXs : AppTokens.iconSm);
    final fg = !enabled
        ? AppTokens.inkMuted.withValues(alpha: 0.4)
        : destructive
        ? AppTokens.signalRec
        : active
        ? AppTokens.accentPrimary
        : AppTokens.inkSecondary;

    return Semantics(
      button: true,
      enabled: enabled,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: active ? AppTokens.activeBg : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            hoverColor: AppTokens.hoverBg,
            child: SizedBox(
              width: boxSize,
              height: boxSize,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(icon, size: iconSize, color: fg),
                  if (showDot)
                    Positioned(
                      right: touch ? 10 : 6,
                      top: touch ? 10 : 6,
                      child: Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: AppTokens.accentPrimary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Density tier for [CapsuleSurface].
enum CapsuleDensity { compact, regular }

/// Semantic capsule primitive for single-line floating/compact controls.
///
/// Capsule geometry is reserved for chips, toggles and compact actions (see
/// `docs/CAPSULE.md`). Cards, panels, inputs, tabs, dialogs and primary buttons
/// keep their concentric [AppTokens.radiusSm]/[AppTokens.radiusMd] corners.
/// On touch layouts the visual capsule stays compact while the hit target
/// expands to [kMinTouchTarget].
class CapsuleSurface extends StatelessWidget {
  const CapsuleSurface({
    required this.label,
    this.icon,
    this.onTap,
    this.selected = false,
    this.destructive = false,
    this.bordered = false,
    this.tooltip,
    this.density = CapsuleDensity.regular,
    this.semanticLabel,
    super.key,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool selected;
  final bool destructive;
  final bool bordered;
  final String? tooltip;
  final CapsuleDensity density;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final touch = isTouchLayout(context);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final compact = density == CapsuleDensity.compact;
    final height = touch ? 36.0 : (compact ? 28.0 : 32.0);
    final horizontalPad = touch ? 14.0 : (compact ? 10.0 : 12.0);
    final bg = destructive
        ? AppTokens.signalRec.withValues(alpha: 0.14)
        : selected
        ? AppTokens.activeBg
        : AppTokens.elevated.withValues(alpha: 0.65);
    final fg = destructive
        ? AppTokens.signalRec
        : selected
        ? AppTokens.accentPrimary
        : AppTokens.inkSecondary;
    final labelSize = compact && !touch
        ? AppTokens.textKicker
        : AppTokens.textMeta;
    final shape = bordered
        ? StadiumBorder(
            side: BorderSide(
              color: destructive
                  ? AppTokens.signalRec.withValues(alpha: 0.45)
                  : AppTokens.borderSubtle,
              width: 0.75,
            ),
          )
        : const StadiumBorder();

    Widget result = Material(
      color: bg,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        hoverColor: AppTokens.hoverBg,
        focusColor: AppTokens.accentPrimary.withValues(alpha: 0.16),
        child: AnimatedContainer(
          duration: AppTokens.duration(
            AppTokens.motionMicro,
            reducedMotion: reducedMotion,
          ),
          curve: AppTokens.curveStandard,
          height: height,
          padding: EdgeInsets.symmetric(horizontal: horizontalPad),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: AppTokens.iconXs, color: fg),
                const SizedBox(width: AppTokens.space1 + 2),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.ui(
                    size: labelSize,
                    weight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (touch && onTap != null) {
      final inner = result;
      result = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: kMinTouchTarget,
            minHeight: kMinTouchTarget,
          ),
          child: Center(widthFactor: 1, heightFactor: 1, child: inner),
        ),
      );
    }
    result = Semantics(
      button: onTap != null,
      enabled: onTap != null,
      selected: selected,
      label: semanticLabel ?? label,
      child: result,
    );
    if (tooltip != null) {
      result = Tooltip(message: tooltip!, child: result);
    }
    return result;
  }
}

/// Calm, borderless-at-rest capsule chip for filters, toggles, and compact
/// actions.
class LocusPillChip extends StatelessWidget {
  const LocusPillChip({
    required this.label,
    required this.onTap,
    this.icon,
    this.selected = false,
    this.destructive = false,
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool selected;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    return CapsuleSurface(
      label: label,
      icon: icon,
      onTap: onTap,
      selected: selected,
      destructive: destructive,
    );
  }
}

/// Recessed segmented control (Linear/Obsidian style) for 2–4 exclusive modes.
class LocusSegmentedSwitch<T> extends StatelessWidget {
  const LocusSegmentedSwitch({
    required this.segments,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final List<({T value, String label, IconData? icon})> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final touch = isTouchLayout(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppTokens.elevated.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm + 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final seg in segments)
            Semantics(
              button: true,
              selected: seg.value == selected,
              label: seg.label,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: () => onChanged(seg.value),
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm - 1),
                  hoverColor: AppTokens.hoverBg,
                  focusColor: AppTokens.accentPrimary.withValues(alpha: 0.16),
                  child: AnimatedContainer(
                    duration: AppTokens.duration(
                      AppTokens.motionMicro,
                      reducedMotion: reducedMotion,
                    ),
                    curve: AppTokens.curveStandard,
                    constraints: BoxConstraints(
                      minHeight: touch ? kMinTouchTarget - 6 : 0,
                    ),
                    padding: EdgeInsets.symmetric(
                      horizontal: AppTokens.space3,
                      vertical: touch ? AppTokens.space2 : AppTokens.space1 + 1,
                    ),
                    decoration: BoxDecoration(
                      color: seg.value == selected
                          ? AppTokens.canvas
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(
                        AppTokens.radiusSm - 1,
                      ),
                      boxShadow: seg.value == selected
                          ? <BoxShadow>[
                              BoxShadow(
                              color: AppTokens.shadowColor.withValues(
                                alpha: AppTokens.shadowColor.a * 0.45,
                              ),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (seg.icon != null) ...[
                        Icon(
                          seg.icon,
                          size: AppTokens.iconXs,
                          color: seg.value == selected
                              ? AppTokens.inkPrimary
                              : AppTokens.inkMuted,
                        ),
                        const SizedBox(width: AppTokens.space1 + 2),
                      ],
                      Text(
                        seg.label,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          weight: seg.value == selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: seg.value == selected
                              ? AppTokens.inkPrimary
                              : AppTokens.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Subtle tabular count/status badge (zero harsh border, pill geometry).
class LocusBadge extends StatelessWidget {
  const LocusBadge({
    required this.label,
    this.accent = false,
    this.color,
    super.key,
  });

  final String label;
  final bool accent;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? (accent ? AppTokens.accentPrimary : AppTokens.inkMuted);
    final bg = color != null
        ? color!.withValues(alpha: 0.14)
        : accent
        ? AppTokens.activeBg
        : AppTokens.elevated.withValues(alpha: 0.85);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppTokens.radiusFull),
      ),
      child: Text(
        label,
        style: AppTheme.ui(
          size: AppTokens.textKicker,
          weight: FontWeight.w600,
          color: fg,
          tabular: true,
        ),
      ),
    );
  }
}

/// Sentence-case section heading with generous top rhythm (Gestalt proximity).
class LocusSectionLabel extends StatelessWidget {
  const LocusSectionLabel(
    this.title, {
    this.padding = const EdgeInsets.fromLTRB(
      AppTokens.space4,
      AppTokens.space6,
      AppTokens.space4,
      AppTokens.space2,
    ),
    this.trailing,
    super.key,
  });

  final String title;
  final EdgeInsetsGeometry padding;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                weight: FontWeight.w600,
                color: AppTokens.inkSecondary,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Centered calm empty/status state with soft circular icon well.
class LocusEmptyState extends StatelessWidget {
  const LocusEmptyState({
    required this.icon,
    required this.title,
    this.detail,
    this.action,
    this.isError = false,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final Widget? action;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final tint = isError ? AppTokens.signalRec : AppTokens.inkMuted;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.space8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: isError
                      ? AppTokens.signalRec.withValues(alpha: 0.12)
                      : AppTokens.surface,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: AppTokens.iconLg, color: tint),
              ),
              const SizedBox(height: AppTokens.space4),
              Text(
                title,
                textAlign: TextAlign.center,
                style: AppTheme.ui(
                  size: AppTokens.textSection,
                  weight: FontWeight.w600,
                  color: AppTokens.inkPrimary,
                ),
              ),
              if (detail != null && detail!.isNotEmpty) ...[
                const SizedBox(height: AppTokens.space2),
                Text(
                  detail!,
                  textAlign: TextAlign.center,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    color: AppTokens.inkSecondary,
                    height: 1.5,
                  ),
                ),
              ],
              if (action != null) ...[
                const SizedBox(height: AppTokens.space5),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
