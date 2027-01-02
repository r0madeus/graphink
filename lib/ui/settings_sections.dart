part of 'settings_screen.dart';

extension _SettingsOverlaySections on _SettingsOverlayState {
  List<Widget> _buildCategoryContent(
    BuildContext context,
    AppLocalizations l10n,
    WorkspaceController controller,
    ModuleRegistry registry,
    _SettingsCategory category,
  ) {
    final q = _query.trim().toLowerCase();
    final categoryMatchedByName =
        q.isEmpty || _categoryLabel(l10n, category).toLowerCase().contains(q);

    bool showRow(List<String> terms) =>
        categoryMatchedByName || _matchesQuery(terms);

    switch (category) {
      case _SettingsCategory.general:
        return [
          _sectionTitle(l10n.settingsGeneral),
          if (showRow([
            l10n.settingsOpenHomeOnStartup,
            l10n.settingsOpenHomeOnStartupDesc,
          ]))
            _settingRow(
              title: l10n.settingsOpenHomeOnStartup,
              description: l10n.settingsOpenHomeOnStartupDesc,
              control: Switch(
                value: controller.openHomeOnStartup,
                onChanged: (value) => controller.setOpenHomeOnStartup(value),
              ),
            ),
          if (showRow([
            l10n.settingsHomeForNewTab,
            l10n.settingsHomeForNewTabDesc,
          ]))
            _settingRow(
              title: l10n.settingsHomeForNewTab,
              description: l10n.settingsHomeForNewTabDesc,
              control: Switch(
                value: controller.homeForNewTab,
                onChanged: (value) => controller.setHomeForNewTab(value),
              ),
            ),
          if (showRow([
            l10n.settingsLanguage,
            l10n.settingsLanguageDesc,
            l10n.languageSystem,
            l10n.languageTurkish,
            l10n.languageEnglish,
          ]))
            _settingRow(
              title: l10n.settingsLanguage,
              description: l10n.settingsLanguageDesc,
              control: Wrap(
                spacing: AppTokens.space1 + 2,
                runSpacing: AppTokens.space1 + 2,
                children: [
                  _choiceChip(
                    l10n.languageSystem,
                    controller.locale == null,
                    () => controller.setLocale(null),
                  ),
                  _choiceChip(
                    l10n.languageTurkish,
                    controller.locale?.languageCode == 'tr',
                    () => controller.setLocale(const Locale('tr')),
                  ),
                  _choiceChip(
                    l10n.languageEnglish,
                    controller.locale?.languageCode == 'en',
                    () => controller.setLocale(const Locale('en')),
                  ),
                ],
              ),
            ),
          if (showRow([
            l10n.settingsVersion,
            l10n.settingsCheckUpdates,
            l10n.settingsCheckUpdatesDesc,
            _appVersion,
          ]))
            _settingRow(
              title: l10n.settingsCheckUpdates,
              description: _appVersion.isEmpty
                  ? l10n.settingsCheckUpdatesDesc
                  : '${l10n.settingsVersion}: $_appVersion',
              showDivider: false,
              control: OutlinedButton.icon(
                onPressed: widget.onCheckUpdates == null
                    ? null
                    : () {
                        widget.onClose();
                        widget.onCheckUpdates?.call();
                      },
                icon: const Icon(LucideIcons.refreshCw, size: AppTokens.iconXs),
                label: Text(l10n.settingsCheckUpdates),
              ),
            ),
        ];
      case _SettingsCategory.editor:
        return [
          _sectionTitle(l10n.settingsEditor),
          if (showRow([
            l10n.settingsEditorLiveDefault,
            l10n.settingsEditorLivePreview,
            l10n.settingsEditorSource,
          ]))
            _settingRow(
              title: l10n.settingsEditorLiveDefault,
              description: l10n.settingsEditorLiveDefaultDesc,
              control: Wrap(
                spacing: AppTokens.space1 + 2,
                runSpacing: AppTokens.space1 + 2,
                children: [
                  _choiceChip(
                    l10n.settingsEditorLivePreview,
                    controller.defaultLivePreview,
                    () => controller.setDefaultLivePreview(true),
                  ),
                  _choiceChip(
                    l10n.settingsEditorSource,
                    !controller.defaultLivePreview,
                    () => controller.setDefaultLivePreview(false),
                  ),
                ],
              ),
            ),
          if (showRow([l10n.settingsSpellcheck, l10n.settingsSpellcheckDesc]))
            _settingRow(
              title: l10n.settingsSpellcheck,
              description: l10n.settingsSpellcheckDesc,
              control: Switch(
                value: controller.spellcheckEnabled,
                onChanged: (value) => controller.setSpellcheckEnabled(value),
              ),
            ),
          if (controller.spellcheckEnabled &&
              showRow([
                l10n.settingsSpellcheckLanguages,
                l10n.settingsSpellcheckLanguagesDesc,
              ]))
            _settingRow(
              title: l10n.settingsSpellcheckLanguages,
              description: l10n.settingsSpellcheckLanguagesDesc,
              control: Wrap(
                spacing: AppTokens.space1 + 2,
                runSpacing: AppTokens.space1 + 2,
                children: [
                  _choiceChip(
                    l10n.languageTurkish,
                    controller.spellcheckLanguages.contains('tr_TR'),
                    () {
                      final next = Set<String>.of(
                        controller.spellcheckLanguages,
                      );
                      if (!next.remove('tr_TR')) next.add('tr_TR');
                      if (next.isNotEmpty) {
                        controller.setSpellcheckLanguages(next);
                      }
                    },
                  ),
                  _choiceChip(
                    l10n.languageEnglish,
                    controller.spellcheckLanguages.contains('en_US'),
                    () {
                      final next = Set<String>.of(
                        controller.spellcheckLanguages,
                      );
                      if (!next.remove('en_US')) next.add('en_US');
                      if (next.isNotEmpty) {
                        controller.setSpellcheckLanguages(next);
                      }
                    },
                  ),
                ],
              ),
            ),
          if (showRow([
            l10n.settingsEditorDefaultView,
            l10n.settingsEditorViewEdit,
            l10n.settingsEditorViewReading,
          ]))
            _settingRow(
              title: l10n.settingsEditorDefaultView,
              description: l10n.settingsEditorDefaultViewDesc,
              showDivider: false,
              control: Wrap(
                spacing: AppTokens.space1 + 2,
                runSpacing: AppTokens.space1 + 2,
                children: [
                  _choiceChip(
                    l10n.settingsEditorViewEdit,
                    controller.defaultEditMode,
                    () => controller.setDefaultEditMode(true),
                  ),
                  _choiceChip(
                    l10n.settingsEditorViewReading,
                    !controller.defaultEditMode,
                    () => controller.setDefaultEditMode(false),
                  ),
                ],
              ),
            ),
        ];
      case _SettingsCategory.files:
        return [
          _sectionTitle(l10n.settingsFiles),
          if (showRow([l10n.openFolder, l10n.reloadFolder]))
            _settingRow(
              title: controller.snapshot.rootPath.isEmpty
                  ? l10n.explorerNoVault
                  : controller.snapshot.rootPath,
              control: Wrap(
                spacing: AppTokens.space2,
                runSpacing: AppTokens.space2,
                children: [
                  OutlinedButton.icon(
                    onPressed: widget.onOpenVault,
                    icon: const Icon(
                      LucideIcons.folderOpen,
                      size: AppTokens.iconXs,
                    ),
                    label: Text(l10n.openFolder),
                  ),
                  OutlinedButton.icon(
                    onPressed: widget.onReloadVault,
                    icon: const Icon(
                      LucideIcons.refreshCw,
                      size: AppTokens.iconXs,
                    ),
                    label: Text(l10n.reloadFolder),
                  ),
                ],
              ),
            ),
          if (showRow([l10n.settingsDailyFolder]))
            _settingRow(
              title: l10n.settingsDailyFolder,
              control: SizedBox(
                width: 220,
                child: TextField(
                  controller: _dailyController,
                  onChanged: (value) {
                    controller.setDailyFolder(value);
                    registry.settings.set('daily-notes.folder', value.trim());
                  },
                  style: AppTheme.ui(size: AppTokens.textMeta),
                  decoration: const InputDecoration(isDense: true),
                ),
              ),
            ),
          if (showRow([l10n.settingsTemplatesFolder]))
            _settingRow(
              title: l10n.settingsTemplatesFolder,
              control: SizedBox(
                width: 220,
                child: TextField(
                  controller: _templatesController,
                  onChanged: (value) {
                    controller.setTemplatesFolder(value);
                    registry.settings.set('templates.folder', value.trim());
                  },
                  style: AppTheme.ui(size: AppTokens.textMeta),
                  decoration: const InputDecoration(isDense: true),
                ),
              ),
            ),
          if (showRow([l10n.settingsConfirmDelete]))
            _settingRow(
              title: l10n.settingsConfirmDelete,
              description: l10n.settingsConfirmDeleteDesc,
              control: Switch(
                value: controller.confirmDelete,
                onChanged: (value) => controller.setConfirmDelete(value),
              ),
            ),
          if (showRow([
            l10n.settingsTrashBehavior,
            l10n.settingsTrashVault,
            l10n.settingsTrashSystem,
            l10n.settingsTrashPermanent,
          ]))
            _settingRow(
              title: l10n.settingsTrashBehavior,
              description: l10n.settingsTrashBehaviorDesc,
              showDivider: false,
              control: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 220),
                child: DropdownButton<TrashBehavior>(
                  isExpanded: true,
                  value: controller.trashBehavior,
                  dropdownColor: AppTokens.overlay,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    color: AppTokens.inkPrimary,
                  ),
                  items: [
                    DropdownMenuItem(
                      value: TrashBehavior.vaultTrash,
                      child: Text(
                        l10n.settingsTrashVault,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(
                      value: TrashBehavior.systemTrash,
                      child: Text(
                        l10n.settingsTrashSystem,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(
                      value: TrashBehavior.permanent,
                      child: Text(
                        l10n.settingsTrashPermanent,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) controller.setTrashBehavior(value);
                  },
                ),
              ),
            ),
        ];
      case _SettingsCategory.appearance:
        return [
          _sectionTitle(l10n.settingsAppearance),
          if (showRow([
            l10n.settingsTheme,
            l10n.settingsThemeSystem,
            l10n.settingsThemeImport,
            ...controller.availableThemes.map((t) => t.name),
          ]))
            _row(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.settingsTheme,
                          style: AppTheme.ui(size: AppTokens.textBody),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _importJsonTheme(context, l10n),
                        icon: const Icon(
                          LucideIcons.upload,
                          size: AppTokens.iconXs,
                        ),
                        label: Text(l10n.settingsThemeImport),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTokens.space3),
                  Wrap(
                    spacing: AppTokens.space2,
                    runSpacing: AppTokens.space2,
                    children: [
                      _themeOptionCard(
                        label: l10n.settingsThemeSystem,
                        swatches: <Color>[
                          LocusPalette.defaultDark.canvas,
                          LocusPalette.paperLight.canvas,
                          LocusPalette.defaultDark.accentPrimary,
                        ],
                        selected:
                            controller.themeId == LocusPalette.systemThemeId,
                        onTap: () =>
                            controller.setThemeId(LocusPalette.systemThemeId),
                      ),
                      for (final palette in controller.availableThemes)
                        _themeOptionCard(
                          label: palette.name,
                          badge: palette.isBuiltIn
                              ? null
                              : l10n.settingsThemeCustom,
                          swatches: <Color>[
                            palette.canvas,
                            palette.surface,
                            palette.accentPrimary,
                          ],
                          selected: controller.themeId == palette.id,
                          onTap: () => controller.setThemeId(palette.id),
                          onDelete: palette.isBuiltIn
                              ? null
                              : () => _confirmDeleteCustomTheme(
                                  context,
                                  l10n,
                                  palette,
                                ),
                          deleteTooltip: l10n.settingsThemeDelete,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          Divider(
            height: 1,
            indent: AppTokens.space5,
            endIndent: AppTokens.space5,
            color: AppTokens.borderSubtle,
          ),
          if (showRow([l10n.settingsFontSize]))
            _settingRow(
              title: l10n.settingsFontSize,
              description: '${(controller.fontScale * 100).round()}%',
              control: SizedBox(
                width: 200,
                child: Slider(
                  value: controller.fontScale.clamp(0.85, 1.35),
                  min: 0.85,
                  max: 1.35,
                  divisions: 10,
                  onChanged: (value) => controller.setFontScale(value),
                ),
              ),
            ),
          if (showRow([l10n.settingsReducedMotion]))
            _settingRow(
              title: l10n.settingsReducedMotion,
              description: l10n.settingsReducedMotionDesc,
              showDivider: false,
              control: Switch(
                value: controller.reducedMotion,
                onChanged: (value) => controller.setReducedMotion(value),
              ),
            ),
        ];
      case _SettingsCategory.hotkeys:
        final commands = registry.commands.commands
            .where((command) {
              if (categoryMatchedByName) return true;
              return command.label(l10n).toLowerCase().contains(q) ||
                  command.id.toLowerCase().contains(q) ||
                  (command.group(l10n)?.toLowerCase().contains(q) ?? false);
            })
            .toList(growable: false);
        return [
          _sectionTitle(l10n.settingsShortcuts),
          _row(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.settingsShortcutHint,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    registry.keybindings.resetAll();
                    _updateState(() {});
                  },
                  child: Text(
                    l10n.settingsResetShortcuts,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            indent: AppTokens.space5,
            endIndent: AppTokens.space5,
            color: AppTokens.borderSubtle,
          ),
          for (final command in commands)
            _shortcutRow(context, registry, command, l10n),
        ];
      case _SettingsCategory.corePlugins:
        final filteredModules = registry.modules.where((m) {
          if (categoryMatchedByName) return true;
          return m.nameBuilder(l10n).toLowerCase().contains(q) ||
              m.id.toLowerCase().contains(q) ||
              (m.descriptionBuilder?.call(l10n).toLowerCase().contains(q) ??
                  false);
        }).toList();
        final schemaFields = <SettingField>[
          for (final schema in registry.settingsSchemas.values)
            for (final field in schema.fields)
              if (!_isHandledByController(field.key) &&
                  (categoryMatchedByName ||
                      field.label(l10n).toLowerCase().contains(q) ||
                      field.key.toLowerCase().contains(q)))
                field,
        ];
        return [
          _sectionTitle(l10n.settingsCorePlugins),
          for (final module in filteredModules)
            _moduleRow(context, registry, module, l10n),
          if (schemaFields.isNotEmpty) ...[
            Divider(
              height: 1,
              indent: AppTokens.space5,
              endIndent: AppTokens.space5,
              color: AppTokens.borderSubtle,
            ),
            _sectionTitle(l10n.settingsModules),
            for (final field in schemaFields)
              _buildSchemaField(field, registry, l10n),
          ],
        ];
      case _SettingsCategory.ai:
        if (!isMcpSupportedPlatform) return const <Widget>[];
        return [McpSettingsSection(controller: widget.controller)];
      case _SettingsCategory.plugins:
        return const <Widget>[];
      case _SettingsCategory.about:
        return [
          _sectionTitle(l10n.settingsAbout),
          _row(
            child: Text(
              l10n.settingsAboutText,
              style: AppTheme.ui(
                size: AppTokens.textBody,
                color: AppTokens.inkSecondary,
                height: 1.5,
              ),
            ),
          ),
          Divider(
            height: 1,
            indent: AppTokens.space5,
            endIndent: AppTokens.space5,
            color: AppTokens.borderSubtle,
          ),
          _settingRow(
            title: _appVersion.isEmpty ? 'Locus' : 'Locus $_appVersion',
            description: l10n.settingsCheckUpdatesDesc,
            showDivider: false,
            control: OutlinedButton.icon(
              onPressed: widget.onCheckUpdates == null
                  ? null
                  : () {
                      widget.onClose();
                      widget.onCheckUpdates?.call();
                    },
              icon: const Icon(LucideIcons.refreshCw, size: AppTokens.iconXs),
              label: Text(l10n.settingsCheckUpdates),
            ),
          ),
        ];
    }
  }
}
