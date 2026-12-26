import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/workspace_layout.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Overlay showing open tabs and split controls for the persisted workspace
/// layout (`.graphink/workspace.json`).
class WorkspaceTabsOverlay extends StatelessWidget {
  const WorkspaceTabsOverlay({
    required this.controller,
    required this.onClose,
    super.key,
  });

  final WorkspaceController controller;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final layout = controller.workspaceLayout;
    final leaves = layout.leaves.toList();
    final titleByPath = <String, String>{
      for (final note in controller.snapshot.notes)
        note.relativePath: note.title,
    };
    return Material(
      color: Colors.transparent,
      child: Container(
        width: (MediaQuery.sizeOf(context).width - 24).clamp(280.0, 600.0),
        constraints: const BoxConstraints(maxHeight: 520),
        decoration: BoxDecoration(
          color: AppTokens.overlay,
          border: Border.all(color: AppTokens.borderStrong, width: 1),
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.space3,
                AppTokens.space2,
                AppTokens.space2,
                AppTokens.space2,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.workspaceTitle,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.close,
                    iconSize: 15,
                    visualDensity: VisualDensity.compact,
                    onPressed: onClose,
                    icon: const Icon(LucideIcons.x, color: AppTokens.inkMuted),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppTokens.border),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(AppTokens.space3),
                children: [
                  for (var i = 0; i < leaves.length; i++) ...[
                    if (i > 0) const SizedBox(height: AppTokens.space2),
                    _buildPane(context, l10n, leaves[i], titleByPath),
                  ],
                  if (leaves.isEmpty)
                    Text(
                      l10n.workspaceEmpty,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPane(
    BuildContext context,
    AppLocalizations l10n,
    PaneLeaf leaf,
    Map<String, String> titleByPath,
  ) {
    final active = leaf.activePath;
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: AppTokens.border, width: 1),
        borderRadius: BorderRadius.circular(AppTokens.radiusXs),
      ),
      padding: const EdgeInsets.all(AppTokens.space2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.tabsTitle,
                  style: AppTheme.mono(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkMuted,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: active == null
                    ? null
                    : () => controller.splitWorkspacePane(
                        leaf.id,
                        SplitAxis.horizontal,
                        notePath: active,
                      ),
                icon: const Icon(LucideIcons.columns2, size: 14),
                label: Text(l10n.splitRight),
              ),
              TextButton.icon(
                onPressed: active == null
                    ? null
                    : () => controller.splitWorkspacePane(
                        leaf.id,
                        SplitAxis.vertical,
                        notePath: active,
                      ),
                icon: const Icon(LucideIcons.rows2, size: 14),
                label: Text(l10n.splitDown),
              ),
            ],
          ),
          if (leaf.tabs.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AppTokens.space2),
              child: Text(
                l10n.workspaceEmpty,
                style: AppTheme.ui(
                  size: AppTokens.textMeta,
                  color: AppTokens.inkMuted,
                ),
              ),
            )
          else
            Wrap(
              spacing: AppTokens.space1,
              runSpacing: AppTokens.space1,
              children: [
                for (final path in leaf.tabs)
                  Container(
                    decoration: BoxDecoration(
                      color: path == active
                          ? AppTokens.elevated
                          : Colors.transparent,
                      border: Border.all(
                        color: path == active
                            ? AppTokens.borderStrong
                            : AppTokens.border,
                        width: 1,
                      ),
                      borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: () =>
                              controller.activateWorkspaceTab(leaf.id, path),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppTokens.space2,
                              vertical: AppTokens.space1,
                            ),
                            child: Text(
                              titleByPath[path] ?? path,
                              style: AppTheme.ui(
                                size: AppTokens.textMeta,
                                color: AppTokens.inkPrimary,
                              ),
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () =>
                              controller.closeWorkspaceTab(leaf.id, path),
                          child: Padding(
                            padding: const EdgeInsets.all(AppTokens.space1),
                            child: Tooltip(
                              message: l10n.closeTab,
                              child: const Icon(
                                LucideIcons.x,
                                size: 12,
                                color: AppTokens.inkMuted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
