import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../core/commands.dart';
import '../core/module.dart';
import '../core/settings.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../theme/locus_palette.dart';
import 'responsive_utils.dart';

enum _SettingsCategory {
  general,
  editor,
  files,
  appearance,
  hotkeys,
  corePlugins,
  plugins,
  about,
}

/// Full settings overlay: language, appearance, module settings, shortcut
/// editor and module toggles.
class SettingsOverlay extends StatefulWidget {
  const SettingsOverlay({
    required this.controller,
    required this.registry,
    required this.onClose,
    required this.onOpenVault,
    required this.onReloadVault,
    super.key,
  });

  final WorkspaceController controller;
  final ModuleRegistry registry;
  final VoidCallback onClose;
  final Future<void> Function() onOpenVault;
  final Future<void> Function() onReloadVault;

  @override
  State<SettingsOverlay> createState() => _SettingsOverlayState();
}

class _SettingsOverlayState extends State<SettingsOverlay> {
  late final TextEditingController _dailyController;
  late final TextEditingController _templatesController;
  final TextEditingController _searchController = TextEditingController();
  _SettingsCategory _category = _SettingsCategory.general;
  String _query = '';
  String _appVersion = '';

  @override
  void initState() {
    super.initState();
    _dailyController = TextEditingController(
      text: widget.controller.dailyFolder,
    );
    _templatesController = TextEditingController(
      text: widget.controller.templatesFolder,
    );
    unawaited(_loadAppVersion());
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      final formatted = info.buildNumber.isNotEmpty
          ? '${info.version}+${info.buildNumber}'
          : info.version;
      if (formatted.isNotEmpty) {
        setState(() => _appVersion = formatted);
      }
    } catch (_) {
      // Headless/widget test environments may not register PackageInfo.
    }
  }

  @override
  void dispose() {
    _dailyController.dispose();
    _templatesController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Widget _sectionTitle(AppLocalizations l10n, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.space4,
        AppTokens.space4,
        AppTokens.space4,
        AppTokens.space2,
      ),
      child: Text(
        title,
        style: AppTheme.ui(
          size: AppTokens.textMeta,
          weight: FontWeight.w700,
          color: AppTokens.inkSecondary,
        ),
      ),
    );
  }

  Widget _row({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.symmetric(
      horizontal: AppTokens.space4,
      vertical: AppTokens.space2,
    ),
  }) {
    return Padding(padding: padding, child: child);
  }

  String _categoryLabel(AppLocalizations l10n, _SettingsCategory category) {
    switch (category) {
      case _SettingsCategory.general:
        return l10n.settingsGeneral;
      case _SettingsCategory.editor:
        return l10n.settingsEditor;
      case _SettingsCategory.files:
        return l10n.settingsFiles;
      case _SettingsCategory.appearance:
        return l10n.settingsAppearance;
      case _SettingsCategory.hotkeys:
        return l10n.settingsHotkeys;
      case _SettingsCategory.corePlugins:
        return l10n.settingsCorePlugins;
      case _SettingsCategory.plugins:
        return l10n.settingsPlugins;
      case _SettingsCategory.about:
        return l10n.settingsAbout;
    }
  }

  IconData _categoryIcon(_SettingsCategory category) {
    switch (category) {
      case _SettingsCategory.general:
        return LucideIcons.settings;
      case _SettingsCategory.editor:
        return LucideIcons.pencil;
      case _SettingsCategory.files:
        return LucideIcons.files;
      case _SettingsCategory.appearance:
        return LucideIcons.sparkles;
      case _SettingsCategory.hotkeys:
        return LucideIcons.terminal;
      case _SettingsCategory.corePlugins:
        return LucideIcons.puzzle;
      case _SettingsCategory.plugins:
        return LucideIcons.layoutGrid;
      case _SettingsCategory.about:
        return LucideIcons.bookOpen;
    }
  }

  String _categorySearchCorpus(
    AppLocalizations l10n,
    _SettingsCategory category,
  ) {
    final buffer = StringBuffer(_categoryLabel(l10n, category));
    switch (category) {
      case _SettingsCategory.general:
        buffer
          ..write(' ')
          ..write(l10n.settingsLanguage)
          ..write(' ')
          ..write(l10n.languageSystem)
          ..write(' ')
          ..write(l10n.languageTurkish)
          ..write(' ')
          ..write(l10n.languageEnglish)
          ..write(' ')
          ..write(l10n.settingsVersion)
          ..write(' ')
          ..write(_appVersion);
        break;
      case _SettingsCategory.editor:
        buffer
          ..write(' ')
          ..write(l10n.settingsEditorLiveDefault)
          ..write(' ')
          ..write(l10n.settingsEditorLivePreview)
          ..write(' ')
          ..write(l10n.settingsEditorSource);
        break;
      case _SettingsCategory.files:
        buffer
          ..write(' ')
          ..write(l10n.openFolder)
          ..write(' ')
          ..write(l10n.reloadFolder)
          ..write(' ')
          ..write(l10n.settingsDailyFolder)
          ..write(' ')
          ..write(l10n.settingsTemplatesFolder)
          ..write(' ')
          ..write(l10n.settingsConfirmDelete)
          ..write(' ')
          ..write(l10n.settingsTrashBehavior)
          ..write(' ')
          ..write(l10n.settingsTrashVault)
          ..write(' ')
          ..write(l10n.settingsTrashPermanent);
        break;
      case _SettingsCategory.appearance:
        buffer
          ..write(' ')
          ..write(l10n.settingsTheme)
          ..write(' ')
          ..write(l10n.settingsThemeSystem)
          ..write(' ')
          ..write(l10n.settingsThemeImport)
          ..write(' ')
          ..write(l10n.settingsFontSize)
          ..write(' ')
          ..write(l10n.settingsReducedMotion);
        for (final palette in widget.controller.availableThemes) {
          buffer
            ..write(' ')
            ..write(palette.name)
            ..write(' ')
            ..write(palette.id);
        }
        break;
      case _SettingsCategory.hotkeys:
        buffer
          ..write(' ')
          ..write(l10n.settingsShortcuts)
          ..write(' ')
          ..write(l10n.settingsResetShortcuts);
        for (final command in widget.registry.commands.commands) {
          buffer
            ..write(' ')
            ..write(command.label(l10n))
            ..write(' ')
            ..write(command.id);
        }
        break;
      case _SettingsCategory.corePlugins:
        buffer
          ..write(' ')
          ..write(l10n.settingsModules);
        for (final module in widget.registry.modules) {
          buffer
            ..write(' ')
            ..write(module.id)
            ..write(' ')
            ..write(module.nameBuilder(l10n));
          if (module.descriptionBuilder != null) {
            buffer
              ..write(' ')
              ..write(module.descriptionBuilder!(l10n));
          }
        }
        for (final schema in widget.registry.settingsSchemas.values) {
          for (final field in schema.fields) {
            buffer
              ..write(' ')
              ..write(field.key)
              ..write(' ')
              ..write(field.label);
          }
        }
        break;
      case _SettingsCategory.plugins:
        buffer
          ..write(' ')
          ..write(l10n.settingsPluginCenterHint)
          ..write(' ')
          ..write(l10n.settingsOpenPluginManager);
        break;
      case _SettingsCategory.about:
        buffer
          ..write(' ')
          ..write(l10n.settingsAboutText)
          ..write(' Locus ')
          ..write(_appVersion);
        break;
    }
    return buffer.toString().toLowerCase();
  }

  List<_SettingsCategory> _matchingCategories(AppLocalizations l10n) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _SettingsCategory.values;
    return _SettingsCategory.values
        .where((category) => _categorySearchCorpus(l10n, category).contains(q))
        .toList(growable: false);
  }

  Widget _buildSearchField(AppLocalizations l10n) {
    return TextField(
      controller: _searchController,
      onChanged: (value) => setState(() => _query = value),
      style: AppTheme.ui(size: AppTokens.textMeta),
      decoration: InputDecoration(
        isDense: true,
        hintText: l10n.settingsSearchHint,
        prefixIcon: const Icon(LucideIcons.search, size: 13),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 28,
          minHeight: 28,
        ),
      ),
    );
  }

  Widget _buildContentPane(
    BuildContext context,
    AppLocalizations l10n,
    WorkspaceController controller,
    ModuleRegistry registry,
    _SettingsCategory? active,
  ) {
    if (active == null) {
      return Center(
        child: Text(
          l10n.settingsNoResults,
          style: AppTheme.ui(
            size: AppTokens.textMeta,
            color: AppTokens.inkMuted,
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: AppTokens.space6),
      children: _buildCategoryContent(
        context,
        l10n,
        controller,
        registry,
        active,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.controller;
    final registry = widget.registry;
    final matching = _matchingCategories(l10n);
    final active = matching.contains(_category)
        ? _category
        : (matching.isNotEmpty ? matching.first : null);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final overlayWidth = (viewportWidth - 24).clamp(
      viewportWidth < 344 ? viewportWidth : 320.0,
      820.0,
    );
    return Material(
      color: Colors.transparent,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        child: Container(
          width: overlayWidth,
          constraints: const BoxConstraints(maxHeight: 680),
          decoration: BoxDecoration(
            color: AppTokens.overlay,
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            border: Border.all(color: AppTokens.border, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.space4,
                AppTokens.space2,
                AppTokens.space2,
                AppTokens.space2,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.settingsTitle,
                      style: AppTheme.ui(
                        size: AppTokens.textSection,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.close,
                    iconSize: 18,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: kMinTouchTarget,
                      minHeight: kMinTouchTarget,
                    ),
                    onPressed: widget.onClose,
                    icon: Icon(LucideIcons.x, color: AppTokens.inkMuted),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: AppTokens.border),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 560;
                  if (compact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          color: AppTokens.surface,
                          padding: const EdgeInsets.fromLTRB(
                            AppTokens.space3,
                            AppTokens.space2,
                            AppTokens.space3,
                            AppTokens.space2,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildSearchField(l10n),
                              const SizedBox(height: AppTokens.space2),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    for (final category in matching)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          right: AppTokens.space1,
                                        ),
                                        child: _choiceChip(
                                          _categoryLabel(l10n, category),
                                          active == category,
                                          () => setState(
                                            () => _category = category,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Divider(height: 1, color: AppTokens.border),
                        Expanded(
                          child: _buildContentPane(
                            context,
                            l10n,
                            controller,
                            registry,
                            active,
                          ),
                        ),
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        width: 188,
                        decoration: BoxDecoration(
                          color: AppTokens.surface,
                          border: Border(
                            right: BorderSide(
                              color: AppTokens.border,
                              width: 1,
                            ),
                          ),
                        ),
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(AppTokens.space2),
                              child: _buildSearchField(l10n),
                            ),
                            Expanded(
                              child: ListView(
                                children: [
                                  for (final category in matching)
                                    InkWell(
                                      onTap: () =>
                                          setState(() => _category = category),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: AppTokens.space3,
                                          vertical: AppTokens.space2,
                                        ),
                                        color: active == category
                                            ? AppTokens.elevated
                                            : Colors.transparent,
                                        child: Row(
                                          children: [
                                            Icon(
                                              _categoryIcon(category),
                                              size: 14,
                                              color: active == category
                                                  ? AppTokens.inkPrimary
                                                  : AppTokens.inkMuted,
                                            ),
                                            const SizedBox(
                                              width: AppTokens.space2,
                                            ),
                                            Expanded(
                                              child: Text(
                                                _categoryLabel(l10n, category),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTheme.ui(
                                                  size: AppTokens.textMeta,
                                                  weight: active == category
                                                      ? FontWeight.w600
                                                      : FontWeight.w400,
                                                  color: active == category
                                                      ? AppTokens.inkPrimary
                                                      : AppTokens.inkSecondary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: _buildContentPane(
                          context,
                          l10n,
                          controller,
                          registry,
                          active,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  List<Widget> _buildCategoryContent(
    BuildContext context,
    AppLocalizations l10n,
    WorkspaceController controller,
    ModuleRegistry registry,
    _SettingsCategory category,
  ) {
    final q = _query.trim().toLowerCase();
    switch (category) {
      case _SettingsCategory.general:
        return [
          _sectionTitle(l10n, l10n.settingsGeneral),
          _row(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.settingsLanguage,
                  style: AppTheme.ui(size: AppTokens.textBody),
                ),
                const SizedBox(height: AppTokens.space1),
                Wrap(
                  spacing: AppTokens.space1,
                  runSpacing: AppTokens.space1,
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
              ],
            ),
          ),
          Divider(height: 1, color: AppTokens.border),
          _row(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.settingsVersion,
                    style: AppTheme.ui(size: AppTokens.textBody),
                  ),
                ),
                Text(
                  _appVersion.isEmpty ? '—' : _appVersion,
                  style: AppTheme.mono(
                    size: AppTokens.textMeta,
                    color: AppTokens.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
        ];
      case _SettingsCategory.editor:
        return [
          _sectionTitle(l10n, l10n.settingsEditor),
          _row(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.settingsEditorLiveDefault,
                  style: AppTheme.ui(size: AppTokens.textBody),
                ),
                const SizedBox(height: AppTokens.space1),
                Wrap(
                  spacing: AppTokens.space1,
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
              ],
            ),
          ),
          _row(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.settingsEditorDefaultView,
                  style: AppTheme.ui(size: AppTokens.textBody),
                ),
                const SizedBox(height: AppTokens.space1),
                Wrap(
                  spacing: AppTokens.space1,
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
              ],
            ),
          ),
        ];
      case _SettingsCategory.files:
        return [
          _sectionTitle(l10n, l10n.settingsFiles),
          _row(
            child: Text(
              controller.snapshot.rootPath.isEmpty
                  ? l10n.explorerNoVault
                  : controller.snapshot.rootPath,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                color: AppTokens.inkSecondary,
              ),
            ),
          ),
          _row(
            child: Wrap(
              spacing: AppTokens.space2,
              runSpacing: AppTokens.space2,
              children: [
                OutlinedButton.icon(
                  onPressed: widget.onOpenVault,
                  icon: const Icon(LucideIcons.folderOpen, size: 14),
                  label: Text(l10n.openFolder),
                ),
                OutlinedButton.icon(
                  onPressed: widget.onReloadVault,
                  icon: const Icon(LucideIcons.refreshCw, size: 14),
                  label: Text(l10n.reloadFolder),
                ),
              ],
            ),
          ),
          _row(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.settingsDailyFolder,
                  style: AppTheme.ui(size: AppTokens.textBody),
                ),
                const SizedBox(height: AppTokens.space1),
                TextField(
                  controller: _dailyController,
                  onSubmitted: (value) {
                    controller.setDailyFolder(value);
                    registry.settings.set('daily-notes.folder', value.trim());
                  },
                  onEditingComplete: () {
                    controller.setDailyFolder(_dailyController.text);
                    registry.settings.set(
                      'daily-notes.folder',
                      _dailyController.text.trim(),
                    );
                  },
                  style: AppTheme.ui(size: AppTokens.textMeta),
                ),
              ],
            ),
          ),
          _row(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.settingsTemplatesFolder,
                  style: AppTheme.ui(size: AppTokens.textBody),
                ),
                const SizedBox(height: AppTokens.space1),
                TextField(
                  controller: _templatesController,
                  onSubmitted: (value) {
                    controller.setTemplatesFolder(value);
                    registry.settings.set('templates.folder', value.trim());
                  },
                  onEditingComplete: () {
                    controller.setTemplatesFolder(_templatesController.text);
                    registry.settings.set(
                      'templates.folder',
                      _templatesController.text.trim(),
                    );
                  },
                  style: AppTheme.ui(size: AppTokens.textMeta),
                ),
              ],
            ),
          ),
          _row(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.settingsConfirmDelete,
                    style: AppTheme.ui(size: AppTokens.textBody),
                  ),
                ),
                Switch(
                  value: controller.confirmDelete,
                  onChanged: (value) => controller.setConfirmDelete(value),
                ),
              ],
            ),
          ),
          _row(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.settingsTrashBehavior,
                    style: AppTheme.ui(size: AppTokens.textBody),
                  ),
                ),
                DropdownButton<TrashBehavior>(
                  value: controller.trashBehavior,
                  dropdownColor: AppTokens.overlay,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    color: AppTokens.inkPrimary,
                  ),
                  items: [
                    DropdownMenuItem(
                      value: TrashBehavior.vaultTrash,
                      child: Text(l10n.settingsTrashVault),
                    ),
                    const DropdownMenuItem(
                      value: TrashBehavior.systemTrash,
                      child: Text('OS System Trash'),
                    ),
                    DropdownMenuItem(
                      value: TrashBehavior.permanent,
                      child: Text(l10n.settingsTrashPermanent),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) controller.setTrashBehavior(value);
                  },
                ),
              ],
            ),
          ),
        ];
      case _SettingsCategory.appearance:
        return [
          _sectionTitle(l10n, l10n.settingsAppearance),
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
                      icon: const Icon(LucideIcons.upload, size: 13),
                      label: Text(l10n.settingsThemeImport),
                    ),
                  ],
                ),
                const SizedBox(height: AppTokens.space2),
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
                          palette.signalRec,
                        ],
                        selected: controller.themeId == palette.id,
                        onTap: () => controller.setThemeId(palette.id),
                        onDelete: palette.isBuiltIn
                            ? null
                            : () => controller.deleteCustomTheme(palette.id),
                        deleteTooltip: l10n.settingsThemeDelete,
                      ),
                  ],
                ),
              ],
            ),
          ),
          _row(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.settingsFontSize,
                        style: AppTheme.ui(size: AppTokens.textBody),
                      ),
                    ),
                    Text(
                      '${(controller.fontScale * 100).round()}%',
                      style: AppTheme.mono(
                        size: AppTokens.textMeta,
                        color: AppTokens.inkSecondary,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: controller.fontScale.clamp(0.85, 1.35),
                  min: 0.85,
                  max: 1.35,
                  divisions: 10,
                  onChanged: (value) => controller.setFontScale(value),
                ),
              ],
            ),
          ),
          _row(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.settingsReducedMotion,
                    style: AppTheme.ui(size: AppTokens.textBody),
                  ),
                ),
                Switch(
                  value: controller.reducedMotion,
                  onChanged: (value) => controller.setReducedMotion(value),
                ),
              ],
            ),
          ),
        ];
      case _SettingsCategory.hotkeys:
        final commands = registry.commands.commands
            .where((command) {
              if (q.isEmpty) return true;
              return command.label(l10n).toLowerCase().contains(q) ||
                  command.id.toLowerCase().contains(q);
            })
            .toList(growable: false);
        return [
          _sectionTitle(l10n, l10n.settingsShortcuts),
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
                    setState(() {});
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
          for (final command in commands)
            _shortcutRow(context, registry, command, l10n),
        ];
      case _SettingsCategory.corePlugins:
        return [
          _sectionTitle(l10n, l10n.settingsCorePlugins),
          for (final module in registry.modules)
            _moduleRow(context, registry, module, l10n),
          if (registry.settingsSchemas.isNotEmpty) ...[
            Divider(height: 1, color: AppTokens.border),
            _sectionTitle(l10n, l10n.settingsModules),
            for (final schema in registry.settingsSchemas.values)
              for (final field in schema.fields)
                if (!_isHandledByController(field.key))
                  _row(child: _buildSchemaField(field, registry)),
          ],
        ];
      case _SettingsCategory.plugins:
        return [
          _sectionTitle(l10n, l10n.settingsPlugins),
          _row(
            child: Text(
              l10n.settingsPluginCenterHint,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                color: AppTokens.inkSecondary,
                height: 1.45,
              ),
            ),
          ),
          _row(
            child: OutlinedButton.icon(
              onPressed: () {
                widget.onClose();
                controller.openOverlay(WorkspaceOverlay.plugins);
              },
              icon: const Icon(LucideIcons.puzzle, size: 14),
              label: Text(l10n.settingsOpenPluginManager),
            ),
          ),
        ];
      case _SettingsCategory.about:
        return [
          _sectionTitle(l10n, l10n.settingsAbout),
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
          _row(
            child: Text(
              _appVersion.isEmpty ? 'Locus' : 'Locus $_appVersion',
              style: AppTheme.mono(
                size: AppTokens.textMeta,
                color: AppTokens.inkMuted,
              ),
            ),
          ),
        ];
    }
  }

  bool _isHandledByController(String key) =>
      key == 'daily-notes.folder' || key == 'templates.folder';

  Widget _choiceChip(String label, bool selected, VoidCallback onTap) {
    final touch = isTouchLayout(context);
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: BoxConstraints(minHeight: touch ? kMinTouchTarget : 28),
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(
          horizontal: touch ? 10 : AppTokens.space2,
          vertical: touch ? 8 : AppTokens.space1,
        ),
        decoration: BoxDecoration(
          color: selected ? AppTokens.elevated : Colors.transparent,
          border: Border.all(
            color: selected ? AppTokens.borderStrong : AppTokens.border,
            width: 1,
          ),
          borderRadius: BorderRadius.circular(AppTokens.radiusXs),
        ),
        child: Text(
          label,
          style: AppTheme.ui(
            size: AppTokens.textMeta,
            color: selected ? AppTokens.inkPrimary : AppTokens.inkSecondary,
            weight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }

  Widget _buildSchemaField(SettingField field, ModuleRegistry registry) {
    final l10n = AppLocalizations.of(context)!;
    switch (field.kind) {
      case SettingKind.toggle:
        final value = registry.settings.getBool(
          field.key,
          fallback: field.defaultValue == true,
        );
        return Row(
          children: [
            Expanded(
              child: Text(
                field.label(l10n),
                style: AppTheme.ui(size: AppTokens.textBody),
              ),
            ),
            Switch(
              value: value,
              onChanged: (next) => registry.settings.set(field.key, next),
            ),
          ],
        );
      case SettingKind.dropdown:
        final current = registry.settings.getString(
          field.key,
          fallback: field.defaultValue?.toString() ?? '',
        );
        return Row(
          children: [
            Expanded(
              child: Text(
                field.label(l10n),
                style: AppTheme.ui(size: AppTokens.textBody),
              ),
            ),
            Flexible(
              child: DropdownButton<String>(
                value: field.options.contains(current)
                    ? current
                    : (field.options.isNotEmpty ? field.options.first : null),
                items: [
                  for (final option in field.options)
                    DropdownMenuItem<String>(
                      value: option,
                      child: Text(
                        field.optionLabelBuilder?.call(l10n, option) ?? option,
                        style: AppTheme.ui(size: AppTokens.textMeta),
                      ),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) registry.settings.set(field.key, value);
                },
              ),
            ),
          ],
        );
      case SettingKind.number:
        final value = registry.settings.getInt(
          field.key,
          fallback: (field.defaultValue as num?)?.toInt() ?? 0,
        );
        return Row(
          children: [
            Expanded(
              child: Text(
                field.label(l10n),
                style: AppTheme.ui(size: AppTokens.textBody),
              ),
            ),
            Flexible(
              child: TextFormField(
                initialValue: '$value',
                style: AppTheme.ui(size: AppTokens.textMeta),
                onFieldSubmitted: (text) {
                  final parsed = int.tryParse(text.trim());
                  if (parsed != null) registry.settings.set(field.key, parsed);
                },
              ),
            ),
          ],
        );
      case SettingKind.text:
        final value = registry.settings.getString(
          field.key,
          fallback: field.defaultValue?.toString() ?? '',
        );
        return Row(
          children: [
            Expanded(
              child: Text(
                field.label(l10n),
                style: AppTheme.ui(size: AppTokens.textBody),
              ),
            ),
            Flexible(
              child: TextFormField(
                key: ValueKey<String>('setting-${field.key}'),
                initialValue: value,
                style: AppTheme.ui(size: AppTokens.textMeta),
                onFieldSubmitted: (text) =>
                    registry.settings.set(field.key, text.trim()),
              ),
            ),
          ],
        );
    }
  }

  Widget _shortcutRow(
    BuildContext context,
    ModuleRegistry registry,
    AppCommand command,
    AppLocalizations l10n,
  ) {
    final bindings = registry.keybindings.bindingsFor(command.id);
    return InkWell(
      onTap: () => _editShortcut(context, registry, command, l10n),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space4,
          vertical: AppTokens.space2,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                command.label(l10n),
                style: AppTheme.ui(size: AppTokens.textMeta),
              ),
            ),
            Text(
              bindings.isEmpty ? '—' : bindings.map(KeyChord.format).join(', '),
              style: AppTheme.mono(
                size: AppTokens.textKicker,
                color: AppTokens.inkSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editShortcut(
    BuildContext context,
    ModuleRegistry registry,
    AppCommand command,
    AppLocalizations l10n,
  ) async {
    final current = registry.keybindings
        .bindingsFor(command.id)
        .map(KeyChord.format)
        .join(', ');
    final controller = TextEditingController(text: current);
    final saved = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(l10n.shortcutEditTitle),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: command.label(l10n),
            hintText: l10n.shortcutPlaceholder,
          ),
          onSubmitted: (value) => Navigator.of(context).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 500), controller.dispose);
    if (saved == null) return;
    final chords = saved
        .split(',')
        .map((chord) => chord.trim())
        .where((chord) => chord.isNotEmpty)
        .toList();
    final ok = registry.keybindings.bind(command.id, chords);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppTokens.overlay,
        content: Text(
          ok ? l10n.shortcutSaved : l10n.shortcutInvalid,
          style: AppTheme.ui(size: AppTokens.textMeta),
        ),
      ),
    );
    setState(() {});
  }

  Widget _moduleRow(
    BuildContext context,
    ModuleRegistry registry,
    LocusModule module,
    AppLocalizations l10n,
  ) {
    final enabled = registry.isEnabled(module.id);
    final requiredBy = registry.modules
        .where(
          (other) =>
              registry.isEnabled(other.id) &&
              other.requires.contains(module.id),
        )
        .map((other) => other.nameBuilder(l10n))
        .toList();
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.space4,
        vertical: AppTokens.space1,
      ),
      child: Row(
        children: [
          Icon(
            module.icon ?? LucideIcons.puzzle,
            size: 16,
            color: AppTokens.inkSecondary,
          ),
          const SizedBox(width: AppTokens.space2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  module.nameBuilder(l10n),
                  style: AppTheme.ui(size: AppTokens.textBody),
                ),
                if (module.descriptionBuilder != null)
                  Text(
                    module.descriptionBuilder!(l10n),
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                if (requiredBy.isNotEmpty)
                  Text(
                    l10n.settingsModuleRequiredBy(requiredBy.join(', ')),
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.statusWarn,
                    ),
                  ),
              ],
            ),
          ),
          Switch(
            value: enabled,
            onChanged: (value) async {
              await registry.setEnabled(module.id, value);
              if (mounted) setState(() {});
            },
          ),
        ],
      ),
    );
  }

  Future<void> _importJsonTheme(
    BuildContext context,
    AppLocalizations l10n,
  ) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (widget.controller.snapshot.isSample ||
        widget.controller.snapshot.rootPath.isEmpty) {
      messenger?.showSnackBar(
        SnackBar(content: Text(l10n.settingsThemeVaultRequired)),
      );
      return;
    }
    final picked = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[
        XTypeGroup(label: 'JSON', extensions: <String>['json']),
      ],
    );
    if (picked == null || picked.path.isEmpty) return;
    try {
      final imported = await widget.controller.importThemeFile(picked.path);
      if (!mounted || imported == null) return;
      messenger?.showSnackBar(
        SnackBar(content: Text(l10n.settingsThemeImported(imported.name))),
      );
    } catch (err) {
      if (!mounted) return;
      messenger?.showSnackBar(
        SnackBar(content: Text(l10n.settingsThemeImportError('$err'))),
      );
    }
  }

  Widget _themeOptionCard({
    required String label,
    required List<Color> swatches,
    required bool selected,
    required VoidCallback onTap,
    String? badge,
    VoidCallback? onDelete,
    String? deleteTooltip,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppTokens.duration(
              AppTokens.motionMicro,
              reducedMotion: MediaQuery.disableAnimationsOf(context),
            ),
        curve: AppTokens.curveStandard,
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space2 + 2,
          vertical: AppTokens.space2,
        ),
        decoration: BoxDecoration(
          color: selected ? AppTokens.elevated : AppTokens.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          border: Border.all(
            color: selected ? AppTokens.signalRec : AppTokens.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final color in swatches)
              Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(
                  color: color,
                  border: Border.all(color: AppTokens.borderStrong, width: 0.75),
                ),
              ),
            const SizedBox(width: 4),
            Text(
              label,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                weight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? AppTokens.inkPrimary : AppTokens.inkSecondary,
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  border: Border.all(color: AppTokens.border, width: 1),
                ),
                child: Text(
                  badge,
                  style: AppTheme.mono(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkMuted,
                  ),
                ),
              ),
            ],
            if (onDelete != null) ...[
              const SizedBox(width: 4),
              InkWell(
                onTap: onDelete,
                child: Tooltip(
                  message: deleteTooltip ?? '',
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                      LucideIcons.trash2,
                      size: 12,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
