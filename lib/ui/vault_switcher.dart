import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Opens the Obsidian-style compact vault switcher popup anchored to the
/// vault footer button.
Future<void> showVaultSwitcherMenu({
  required BuildContext anchorContext,
  required WorkspaceController controller,
  required AppLocalizations l10n,
  required VoidCallback onOpenFolder,
}) async {
  final box = anchorContext.findRenderObject() as RenderBox?;
  final overlay = Overlay.of(anchorContext).context.findRenderObject();
  if (box == null || overlay is! RenderBox) return;
  final global = box.localToGlobal(Offset.zero, ancestor: overlay);
  final rect = RelativeRect.fromRect(
    Rect.fromLTWH(global.dx, global.dy + box.size.height, 1, 1),
    Offset.zero & overlay.size,
  );

  final paths = <String>[];
  final snapshot = controller.snapshot;
  if (!snapshot.isSample &&
      snapshot.rootPath.isNotEmpty &&
      !paths.contains(snapshot.rootPath)) {
    paths.add(snapshot.rootPath);
  }
  for (final path in controller.recentVaultPaths) {
    if (!paths.contains(path)) paths.add(path);
  }
  final activePath = snapshot.isSample ? null : snapshot.rootPath;

  final action = await showMenu<String>(
    context: anchorContext,
    position: rect,
    color: AppTokens.overlay,
    items: <PopupMenuEntry<String>>[
      if (paths.isNotEmpty) ...[
        PopupMenuItem<String>(
          enabled: false,
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
          child: Text(
            l10n.vaultRecent,
            style: AppTheme.ui(
              size: AppTokens.textKicker,
              weight: FontWeight.w600,
              color: AppTokens.inkMuted,
            ),
          ),
        ),
        for (final path in paths)
          PopupMenuItem<String>(
            value: 'vault:$path',
            height: 36,
            child: Tooltip(
              message: path,
              waitDuration: const Duration(milliseconds: 320),
              child: Row(
                children: [
                  Icon(
                    p.equals(activePath ?? '', path)
                        ? LucideIcons.check
                        : LucideIcons.folder,
                    size: AppTokens.iconXs,
                    color: p.equals(activePath ?? '', path)
                        ? AppTokens.accentPrimary
                        : AppTokens.inkMuted,
                  ),
                  const SizedBox(width: AppTokens.space2 + 2),
                  Expanded(
                    child: Text(
                      p.basename(path),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        weight: p.equals(activePath ?? '', path)
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: AppTokens.inkPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        const PopupMenuDivider(height: 1),
      ],
      PopupMenuItem<String>(
        value: 'manage',
        height: 36,
        child: Row(
          children: [
            Icon(
              LucideIcons.folderKanban,
              size: AppTokens.iconXs,
              color: AppTokens.inkSecondary,
            ),
            const SizedBox(width: AppTokens.space2 + 2),
            Text(
              l10n.vaultManagerTitle,
              style: AppTheme.ui(size: AppTokens.textMeta),
            ),
          ],
        ),
      ),
      PopupMenuItem<String>(
        value: 'open',
        height: 36,
        child: Row(
          children: [
            Icon(
              LucideIcons.folderOpen,
              size: AppTokens.iconXs,
              color: AppTokens.inkSecondary,
            ),
            const SizedBox(width: AppTokens.space2 + 2),
            Text(
              l10n.openFolder,
              style: AppTheme.ui(size: AppTokens.textMeta),
            ),
          ],
        ),
      ),
    ],
  );
  if (action == null) return;
  if (action.startsWith('vault:')) {
    final target = action.substring('vault:'.length);
    if (p.equals(activePath ?? '', target)) return;
    await controller.openVaultDirectory(target);
  } else if (action == 'manage') {
    controller.openOverlay(WorkspaceOverlay.vaultManager);
  } else if (action == 'open') {
    onOpenFolder();
  }
}
