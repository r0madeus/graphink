import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/home_model.dart';
import '../../core/module.dart';
import '../../l10n/app_localizations.dart';
import '../../state/workspace_controller.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_tokens.dart';

/// Customizable Calm Paper Home dashboard: responsive widget grid, persisted
/// `.locus/home.json` layout, edit mode with drag reorder/add/remove/resize and
/// per-widget settings.
class HomeView extends StatefulWidget {
  const HomeView({
    required this.controller,
    required this.widgets,
    required this.onOpenNote,
    required this.onOpenDailyNote,
    required this.onOpenNewNote,
    required this.onOpenVaultHealth,
    required this.onOpenActiveRecall,
    required this.onOpenGraph,
    required this.onOpenRss,
    super.key,
  });

  final WorkspaceController controller;
  final List<HomeWidgetContribution> widgets;
  final void Function(String path, {bool newTab}) onOpenNote;
  final Future<void> Function(DateTime date) onOpenDailyNote;
  final VoidCallback onOpenNewNote;
  final VoidCallback onOpenVaultHealth;
  final VoidCallback onOpenActiveRecall;
  final void Function(String? path) onOpenGraph;
  final VoidCallback onOpenRss;

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  bool _editMode = false;
  bool _showAddPicker = false;

  WorkspaceController get _controller => widget.controller;

  void _toggleEdit() {
    setState(() {
      _editMode = !_editMode;
      if (!_editMode) _showAddPicker = false;
    });
  }

  void _mutateLayout(
    void Function(HomeLayout layout) mutate, {
    bool persist = true,
  }) {
    final layout = _controller.homeLayout;
    mutate(layout);
    unawaited(_controller.updateHomeLayout(layout, persist: persist));
    if (mounted) setState(() {});
  }

  void _updateWidgetConfig(String id, Map<String, dynamic> config) {
    _mutateLayout((layout) => layout.updateWidget(id, config: config));
  }

  void _moveWidget(int from, int to) {
    if (from == to) return;
    _mutateLayout((layout) => layout.moveWidget(from, to));
  }

  Future<void> _openWidgetSettings(
    HomeWidgetContribution contribution,
    HomeWidgetConfig widgetConfig,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final settingsBuilder = contribution.settingsBuilder;
    if (settingsBuilder == null) return;
    var localConfig = Map<String, dynamic>.of(widgetConfig.config);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          return AlertDialog(
            backgroundColor: AppTokens.overlay,
            title: Text(
              contribution.titleBuilder(l10n),
              style: AppTheme.heading(size: AppTokens.textSection),
            ),
            content: SizedBox(
              width: 360,
              child: SingleChildScrollView(
                child: settingsBuilder(dialogContext, l10n, localConfig, (
                  next,
                ) {
                  localConfig = Map<String, dynamic>.of(next);
                  _updateWidgetConfig(widgetConfig.id, localConfig);
                  setDialogState(() {});
                  if (mounted) setState(() {});
                }),
              ),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.homeWidgetSettingsDone),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 600;
            final columns = constraints.maxWidth >= 900
                ? 3
                : constraints.maxWidth >= 580
                ? 2
                : 1;
            final horizontalPad = compact ? AppTokens.space4 : AppTokens.space6;
            final available = constraints.maxWidth - horizontalPad * 2;
            const gap = 14.0;
            final columnWidth = (available - gap * (columns - 1)) / columns;
            final layout = _controller.homeLayout;
            final visible =
                <
                  ({
                    int index,
                    HomeWidgetConfig config,
                    HomeWidgetContribution contribution,
                  })
                >[];
            for (var i = 0; i < layout.widgets.length; i++) {
              final config = layout.widgets[i];
              final contribution = widget.widgets
                  .where((c) => c.id == config.type)
                  .firstOrNull;
              if (contribution == null) continue;
              if (config.hidden && !_editMode) continue;
              visible.add((
                index: i,
                config: config,
                contribution: contribution,
              ));
            }
            final material = MaterialLocalizations.of(context);
            // Fill the tab area so the dashboard anchors to the top instead of
            // being vertically centered by AnimatedSwitcher's Stack.
            return SizedBox.expand(
              child: SingleChildScrollView(
                key: const ValueKey('home-scroll'),
                padding: EdgeInsets.fromLTRB(
                  horizontalPad,
                  compact ? AppTokens.space4 : AppTokens.space5,
                  horizontalPad,
                  AppTokens.space6,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1240),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildWelcomeStrip(context, l10n, material, compact),
                        if (_editMode) ...[
                          const SizedBox(height: AppTokens.space4),
                          _buildEditBar(l10n),
                        ],
                        if (_editMode && _showAddPicker) ...[
                          const SizedBox(height: AppTokens.space3),
                          _buildAddPicker(l10n),
                        ],
                        const SizedBox(height: AppTokens.space4),
                        if (visible.isEmpty)
                          _buildEmptyState(l10n)
                        else
                          Wrap(
                            spacing: gap,
                            runSpacing: gap,
                            children: [
                              for (final entry in visible)
                                SizedBox(
                                  width:
                                      columnWidth *
                                          entry.config.span.clamp(1, columns) +
                                      gap *
                                          (entry.config.span.clamp(1, columns) -
                                              1),
                                  child: _buildCardShell(
                                    context,
                                    l10n,
                                    entry.index,
                                    entry.config,
                                    entry.contribution,
                                    columns,
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildWelcomeStrip(
    BuildContext context,
    AppLocalizations l10n,
    MaterialLocalizations material,
    bool compact,
  ) {
    final vaultName = _controller.snapshot.isSample
        ? 'Locus'
        : _controller.snapshot.name.split('·').first.trim();
    final dateText = material.formatFullDate(DateTime.now());
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.homeTitle, style: AppTheme.heading(size: compact ? 23 : 27)),
        const SizedBox(height: 2),
        Text(
          '$dateText · $vaultName',
          style: AppTheme.ui(
            size: AppTokens.textKicker,
            color: AppTokens.inkMuted,
          ),
        ),
      ],
    );
    final actions = Wrap(
      spacing: AppTokens.space2,
      runSpacing: AppTokens.space1,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        TextButton.icon(
          onPressed: () => unawaited(widget.onOpenDailyNote(DateTime.now())),
          icon: const Icon(LucideIcons.calendarDays, size: AppTokens.iconXs),
          label: Text(l10n.homeDailyNote),
        ),
        TextButton.icon(
          onPressed: widget.onOpenNewNote,
          icon: const Icon(LucideIcons.squarePen, size: AppTokens.iconXs),
          label: Text(l10n.homeNewNote),
        ),
        FilledButton.tonalIcon(
          onPressed: _toggleEdit,
          icon: Icon(
            _editMode ? LucideIcons.check : LucideIcons.pencil,
            size: AppTokens.iconXs,
          ),
          label: Text(_editMode ? l10n.homeDone : l10n.homeEdit),
        ),
      ],
    );
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          title,
          const SizedBox(height: AppTokens.space2),
          actions,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: title),
        actions,
      ],
    );
  }

  Widget _buildEditBar(AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.space3,
        vertical: AppTokens.space2,
      ),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.borderSubtle),
      ),
      child: Wrap(
        spacing: AppTokens.space2,
        runSpacing: AppTokens.space1,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OutlinedButton.icon(
            onPressed: () => setState(() => _showAddPicker = !_showAddPicker),
            icon: const Icon(LucideIcons.plus, size: AppTokens.iconXs),
            label: Text(l10n.homeAddWidget),
          ),
          TextButton.icon(
            onPressed: () {
              unawaited(_controller.resetHomeLayout());
              setState(() {});
            },
            icon: const Icon(LucideIcons.rotateCcw, size: AppTokens.iconXs),
            label: Text(l10n.homeResetLayout),
          ),
          Text(
            l10n.homeEditHint,
            style: AppTheme.ui(
              size: AppTokens.textKicker,
              color: AppTokens.inkMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAddPicker(AppLocalizations l10n) {
    final contributions = widget.widgets;
    final core = contributions
        .where((c) => c.moduleId == 'home')
        .toList(growable: false);
    final extras = contributions
        .where((c) => c.moduleId != 'home')
        .toList(growable: false);
    Widget entry(HomeWidgetContribution c) {
      return InkWell(
        onTap: () {
          _mutateLayout(
            (layout) => layout.addWidget(c.id, span: c.defaultSpan),
          );
          setState(() => _showAddPicker = false);
        },
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space3,
            vertical: AppTokens.space2,
          ),
          decoration: BoxDecoration(
            color: AppTokens.canvas,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            border: Border.all(color: AppTokens.borderSubtle),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(c.icon, size: AppTokens.iconSm, color: AppTokens.inkMuted),
              const SizedBox(width: AppTokens.space2),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    c.titleBuilder(l10n),
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      weight: FontWeight.w600,
                    ),
                  ),
                  if (c.descriptionBuilder != null)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 220),
                      child: Text(
                        c.descriptionBuilder!(l10n),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: AppTokens.space3),
              Icon(
                LucideIcons.plus,
                size: AppTokens.iconSm,
                color: AppTokens.accentPrimary,
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(AppTokens.space3),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (core.isNotEmpty) ...[
            Text(
              l10n.homeAddWidgetCore,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                weight: FontWeight.w600,
                color: AppTokens.inkMuted,
              ),
            ),
            const SizedBox(height: AppTokens.space2),
            Wrap(
              spacing: AppTokens.space2,
              runSpacing: AppTokens.space2,
              children: [for (final c in core) entry(c)],
            ),
          ],
          if (extras.isNotEmpty) ...[
            if (core.isNotEmpty) const SizedBox(height: AppTokens.space3),
            Text(
              l10n.homeAddWidgetModules,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                weight: FontWeight.w600,
                color: AppTokens.inkMuted,
              ),
            ),
            const SizedBox(height: AppTokens.space2),
            Wrap(
              spacing: AppTokens.space2,
              runSpacing: AppTokens.space2,
              children: [for (final c in extras) entry(c)],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyState(AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.space5,
        vertical: AppTokens.space6,
      ),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.borderSubtle),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            LucideIcons.layoutDashboard,
            size: AppTokens.iconLg,
            color: AppTokens.inkMuted,
          ),
          const SizedBox(height: AppTokens.space3),
          Text(
            l10n.homeEmptyTitle,
            style: AppTheme.ui(
              size: AppTokens.textBody,
              weight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppTokens.space1),
          Text(
            l10n.homeEmptyBody,
            textAlign: TextAlign.center,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              color: AppTokens.inkMuted,
            ),
          ),
          const SizedBox(height: AppTokens.space4),
          Wrap(
            spacing: AppTokens.space2,
            children: [
              FilledButton.icon(
                onPressed: () => setState(() {
                  _editMode = true;
                  _showAddPicker = true;
                }),
                icon: const Icon(LucideIcons.plus, size: AppTokens.iconXs),
                label: Text(l10n.homeAddWidget),
              ),
              OutlinedButton.icon(
                onPressed: () => unawaited(_controller.resetHomeLayout()),
                icon: const Icon(LucideIcons.rotateCcw, size: AppTokens.iconXs),
                label: Text(l10n.homeResetLayout),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCardShell(
    BuildContext context,
    AppLocalizations l10n,
    int index,
    HomeWidgetConfig config,
    HomeWidgetContribution contribution,
    int columns,
  ) {
    final hidden = config.hidden;
    Widget card = Container(
      key: ValueKey('home-widget-${config.id}'),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        border: Border.all(
          color: _editMode
              ? AppTokens.accentPrimary.withValues(alpha: 0.28)
              : AppTokens.borderSubtle,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(
              AppTokens.space4,
              AppTokens.space3,
              AppTokens.space2,
              AppTokens.space2,
            ),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  contribution.icon,
                  size: AppTokens.iconSm,
                  color: AppTokens.inkMuted,
                ),
                const SizedBox(width: AppTokens.space2),
                Expanded(
                  child: Text(
                    contribution.titleBuilder(l10n),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
                if (hidden)
                  Padding(
                    padding: const EdgeInsets.only(right: AppTokens.space1),
                    child: Text(
                      l10n.homeHiddenBadge,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                  ),
                if (_editMode)
                  ..._editControls(
                    context,
                    l10n,
                    index,
                    config,
                    contribution,
                    columns,
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppTokens.space4),
            child: contribution.builder(
              context,
              l10n,
              config.config,
              (nextConfig) => _updateWidgetConfig(config.id, nextConfig),
            ),
          ),
        ],
      ),
    );
    // Keep the wrapper tree stable across normal/edit mode so widget-local
    // state (selected heatmap day, RSS tab, quick-capture draft) survives the
    // toggle instead of being unmounted and reloaded.
    final wrapped = Opacity(opacity: hidden ? 0.55 : 1.0, child: card);
    return DragTarget<int>(
      onWillAcceptWithDetails: (details) => _editMode && details.data != index,
      onAcceptWithDetails: (details) {
        if (_editMode) _moveWidget(details.data, index);
      },
      builder: (context, candidates, rejected) {
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            border: Border.all(
              color: _editMode && candidates.isNotEmpty
                  ? AppTokens.accentPrimary
                  : Colors.transparent,
              width: 1.5,
            ),
          ),
          padding: EdgeInsets.all(_editMode ? 2 : 0),
          child: wrapped,
        );
      },
    );
  }

  List<Widget> _editControls(
    BuildContext context,
    AppLocalizations l10n,
    int index,
    HomeWidgetConfig config,
    HomeWidgetContribution contribution,
    int columns,
  ) {
    return [
      Draggable<int>(
        data: index,
        feedback: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: AppTokens.space2,
            ),
            decoration: BoxDecoration(
              color: AppTokens.overlay,
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              border: Border.all(color: AppTokens.borderSubtle),
              boxShadow: AppTheme.floatingShadow(),
            ),
            child: Text(
              contribution.titleBuilder(l10n),
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                weight: FontWeight.w600,
              ),
            ),
          ),
        ),
        child: _editIcon(
          tooltip: l10n.homeWidgetDrag,
          icon: LucideIcons.gripVertical,
        ),
      ),
      PopupMenuButton<int>(
        tooltip: l10n.homeWidgetSpan,
        padding: EdgeInsets.zero,
        iconSize: AppTokens.iconXs,
        constraints: const BoxConstraints(minWidth: 90),
        onSelected: (span) {
          _mutateLayout((layout) {
            layout.updateWidget(config.id, span: span);
          });
        },
        itemBuilder: (context) => [
          for (var span = 1; span <= columns; span++)
            PopupMenuItem<int>(
              value: span,
              height: 34,
              child: Text(
                l10n.homeWidgetSpanLabel(span),
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  weight: span == config.span
                      ? FontWeight.w600
                      : FontWeight.w400,
                  color: span == config.span
                      ? AppTokens.accentPrimary
                      : AppTokens.inkPrimary,
                ),
              ),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.columns3,
                size: AppTokens.iconXs,
                color: AppTokens.inkMuted,
              ),
              const SizedBox(width: 2),
              Text(
                '${config.span.clamp(1, columns)}×',
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                  tabular: true,
                ),
              ),
            ],
          ),
        ),
      ),
      if (contribution.settingsBuilder != null)
        InkWell(
          onTap: () => unawaited(_openWidgetSettings(contribution, config)),
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          hoverColor: AppTokens.hoverBg,
          child: Tooltip(
            message: l10n.homeWidgetSettings,
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: Icon(
                LucideIcons.settings,
                size: AppTokens.iconXs,
                color: AppTokens.inkMuted,
              ),
            ),
          ),
        ),
      InkWell(
        onTap: () {
          _mutateLayout((layout) {
            layout.updateWidget(config.id, hidden: !config.hidden);
          });
        },
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        child: Tooltip(
          message: config.hidden ? l10n.homeShowWidget : l10n.homeHideWidget,
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Icon(
              config.hidden ? LucideIcons.eye : LucideIcons.eyeOff,
              size: AppTokens.iconXs,
              color: AppTokens.inkMuted,
            ),
          ),
        ),
      ),
      InkWell(
        onTap: () {
          _mutateLayout((layout) => layout.removeWidget(config.id));
        },
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        child: Tooltip(
          message: l10n.homeRemoveWidget,
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Icon(
              LucideIcons.trash2,
              size: AppTokens.iconXs,
              color: AppTokens.signalRec,
            ),
          ),
        ),
      ),
    ];
  }

  Widget _editIcon({required String tooltip, required IconData icon}) {
    return Tooltip(
      message: tooltip,
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Icon(icon, size: AppTokens.iconXs, color: AppTokens.inkMuted),
      ),
    );
  }
}
