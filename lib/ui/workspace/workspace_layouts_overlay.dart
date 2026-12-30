import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../l10n/app_localizations.dart';
import '../../state/workspace_controller.dart';
import '../../state/workspace_session.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_tokens.dart';
import '../responsive_utils.dart';

/// Named workspace layouts (Obsidian Workspaces plugin equivalent).
class WorkspaceLayoutsOverlay extends StatefulWidget {
  const WorkspaceLayoutsOverlay({
    required this.controller,
    required this.session,
    required this.onClose,
    super.key,
  });

  final WorkspaceController controller;
  final WorkspaceSession session;
  final VoidCallback onClose;

  @override
  State<WorkspaceLayoutsOverlay> createState() =>
      _WorkspaceLayoutsOverlayState();
}

class _WorkspaceLayoutsOverlayState extends State<WorkspaceLayoutsOverlay> {
  final TextEditingController _name = TextEditingController();
  Map<String, dynamic> _layouts = const {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final layouts = await widget.session.loadNamedLayouts();
    if (!mounted) return;
    setState(() {
      _layouts = layouts;
      _loading = false;
    });
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    await widget.session.saveNamedLayout(name);
    _name.clear();
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final names = _layouts.keys.toList()..sort();
    final touch = isTouchLayout(context);
    return Material(
      color: Colors.transparent,
      child: Container(
        width: (MediaQuery.sizeOf(context).width - 24).clamp(300.0, 560.0),
        constraints: const BoxConstraints(maxHeight: 560),
        decoration: BoxDecoration(
          color: AppTokens.overlay,
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          border: Border.all(color: AppTokens.borderSubtle, width: 1),
          boxShadow: AppTheme.elevatedShadow(),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: touch
                  ? AppTokens.mobileTopBarHeight
                  : AppTokens.modalHeaderHeight,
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
                  Expanded(
                    child: Text(
                      l10n.workspaceLayoutsTitle,
                      style: AppTheme.ui(
                        size: AppTokens.textSection,
                        weight: FontWeight.w600,
                        color: AppTokens.inkPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.close,
                    iconSize: touch ? AppTokens.iconMd : AppTokens.iconSm,
                    padding: EdgeInsets.zero,
                    constraints: BoxConstraints(
                      minWidth: touch ? kMinTouchTarget : 32,
                      minHeight: touch ? kMinTouchTarget : 32,
                    ),
                    onPressed: widget.onClose,
                    icon: Icon(LucideIcons.x, color: AppTokens.inkSecondary),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppTokens.space4),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _name,
                      style: AppTheme.ui(size: AppTokens.textMeta),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: l10n.layoutNameHint,
                      ),
                      onSubmitted: (_) => _save(),
                    ),
                  ),
                  const SizedBox(width: AppTokens.space3),
                  FilledButton(onPressed: _save, child: Text(l10n.saveLayout)),
                ],
              ),
            ),
            Divider(height: 1, color: AppTokens.borderSubtle),
            Flexible(
              child: _loading
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(AppTokens.space5),
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    )
                  : names.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(AppTokens.space5),
                      child: Text(
                        l10n.noSavedLayouts,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                    )
                  : ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(AppTokens.space4),
                      children: [
                        for (final name in names)
                          Container(
                            margin: const EdgeInsets.only(
                              bottom: AppTokens.space2,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppTokens.space3,
                              vertical: AppTokens.space2 + 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppTokens.surface,
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusSm,
                              ),
                              border: Border.all(
                                color: AppTokens.borderSubtle,
                                width: 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  LucideIcons.layoutPanelLeft,
                                  size: AppTokens.iconSm,
                                  color: AppTokens.inkMuted,
                                ),
                                const SizedBox(width: AppTokens.space3),
                                Expanded(
                                  child: Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.ui(
                                      size: AppTokens.textBody,
                                      weight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () {
                                    widget.session.restoreNamedLayout(
                                      Map<String, dynamic>.from(
                                        _layouts[name] as Map,
                                      ),
                                    );
                                    widget.onClose();
                                  },
                                  child: Text(l10n.loadLayout),
                                ),
                                IconButton(
                                  tooltip: l10n.deleteLayout,
                                  iconSize: AppTokens.iconSm,
                                  padding: EdgeInsets.zero,
                                  constraints: BoxConstraints(
                                    minWidth: touch ? kMinTouchTarget : 32,
                                    minHeight: touch ? kMinTouchTarget : 32,
                                  ),
                                  onPressed: () async {
                                    await widget.session.deleteNamedLayout(
                                      name,
                                    );
                                    await _reload();
                                  },
                                  icon: Icon(
                                    LucideIcons.trash2,
                                    color: AppTokens.inkMuted,
                                  ),
                                ),
                              ],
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
}
