part of 'workspace_shell.dart';

extension _WorkspaceShellOverlays on _WorkspaceShellState {
  Widget _buildOverlayStack(
    Widget base, {
    required WorkspaceController controller,
    required AppLocalizations l10n,
  }) {
    final popoutNote = _popoutNotePath == null
        ? null
        : controller.snapshot.notes
              .where((n) => n.relativePath == _popoutNotePath)
              .firstOrNull;
    return Stack(
      children: [
        Positioned.fill(child: base),
        if (popoutNote != null)
          FloatingNoteWindow(
            note: popoutNote,
            controller: controller,
            onClose: () => _updateState(() => _popoutNotePath = null),
            onDockBack: () {
              final target = popoutNote.relativePath;
              _updateState(() => _popoutNotePath = null);
              unawaited(_openNoteInNewTab(target));
            },
          ),
        Positioned.fill(
          child: ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[
              controller.overlayListenable,
              controller.displayListenable,
            ]),
            builder: (context, _) {
              final panel = _buildOverlayPanel(controller, l10n);
              return AnimatedOverlayTransition(
                visible: panel != null,
                reducedMotion: controller.reducedMotion,
                onDismiss: controller.closeOverlay,
                child: panel == null
                    ? null
                    : SafeArea(
                        key: panel.key,
                        child: Padding(
                          padding: const EdgeInsets.all(AppTokens.space3),
                          child: panel,
                        ),
                      ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget? _buildOverlayPanel(
    WorkspaceController controller,
    AppLocalizations l10n,
  ) {
    switch (controller.overlay) {
      case WorkspaceOverlay.quickSwitcher:
        return QuickSwitcherOverlay(
          key: const ValueKey<String>('overlay_quick_switcher'),
          controller: controller,
          onClose: controller.closeOverlay,
          onOpenInNewTab: (path) => unawaited(_openNoteInNewTab(path)),
          onOpenToRight: (path) => unawaited(_openNoteToRight(path)),
        );
      case WorkspaceOverlay.commandPalette:
        return CommandPaletteOverlay(
          key: const ValueKey<String>('overlay_command_palette'),
          registry: _modules,
          controller: controller,
          onClose: controller.closeOverlay,
        );
      case WorkspaceOverlay.globalSearch:
        return GlobalSearchOverlay(
          key: const ValueKey<String>('overlay_global_search'),
          controller: controller,
          onClose: controller.closeOverlay,
        );
      case WorkspaceOverlay.contextPanel:
        return ContextPanelOverlay(
          key: const ValueKey<String>('overlay_context_panel'),
          controller: controller,
          onClose: controller.closeOverlay,
        );
      case WorkspaceOverlay.settings:
        return SettingsOverlay(
          key: const ValueKey<String>('overlay_settings'),
          controller: controller,
          registry: _modules,
          onClose: controller.closeOverlay,
          onOpenVault: _pickVaultFolder,
          onReloadVault: controller.reloadCurrentVault,
          onCheckUpdates: _openUpdateDialog,
        );
      case WorkspaceOverlay.templates:
        return TemplateChooserOverlay(
          key: const ValueKey<String>('overlay_templates'),
          controller: controller,
          onChoose: _createNoteFromTemplate,
          onClose: controller.closeOverlay,
        );
      case WorkspaceOverlay.bookmarks:
        return BookmarksOverlay(
          key: const ValueKey<String>('overlay_bookmarks'),
          controller: controller,
          onClose: controller.closeOverlay,
        );
      case WorkspaceOverlay.workspace:
        return WorkspaceLayoutsOverlay(
          key: const ValueKey<String>('overlay_workspace'),
          controller: controller,
          session: _session,
          onClose: controller.closeOverlay,
        );
      case WorkspaceOverlay.plugins:
        return PluginManagerOverlay(
          key: const ValueKey<String>('overlay_plugins'),
          controller: controller,
          onClose: controller.closeOverlay,
          onPluginsChanged: () => unawaited(_syncPluginCommands()),
        );
      case WorkspaceOverlay.relationQuery:
        return RelationQueryOverlay(
          key: const ValueKey<String>('overlay_relation_query'),
          controller: controller,
          onClose: controller.closeOverlay,
        );
      case WorkspaceOverlay.globalReplace:
        return GlobalReplaceOverlay(
          key: const ValueKey<String>('overlay_global_replace'),
          controller: controller,
          onClose: controller.closeOverlay,
        );
      case WorkspaceOverlay.reminders:
        return RemindersOverlay(
          key: const ValueKey<String>('overlay_reminders'),
          controller: controller,
          onClose: controller.closeOverlay,
        );
      case WorkspaceOverlay.onboarding:
        return OnboardingOverlay(
          key: const ValueKey<String>('overlay_onboarding'),
          controller: controller,
          onDone: () async {
            await controller.preferences.saveOnboardingSeen(true);
            controller.closeOverlay();
          },
        );
      case WorkspaceOverlay.vaultManager:
        return VaultManagerOverlay(
          key: const ValueKey<String>('overlay_vault_manager'),
          controller: controller,
          onClose: controller.closeOverlay,
          onOpenVault: _pickVaultFolder,
          startHealth: controller.consumePendingVaultHealthRequest(),
        );
      case WorkspaceOverlay.none:
        return null;
    }
  }
}
