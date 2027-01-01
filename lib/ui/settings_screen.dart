import 'dart:async';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../core/bridge/generated/api/plugin_api.dart' as plugin_bridge;
import '../core/commands.dart';
import '../core/mcp_service.dart';
import '../core/module.dart';
import '../core/settings.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../theme/locus_palette.dart';
import 'mcp_settings_section.dart';
import 'plugin_manager.dart';
import 'responsive_utils.dart';

enum _SettingsCategory {
  general,
  editor,
  files,
  appearance,
  hotkeys,
  ai,
  corePlugins,
  plugins,
  about,
}

/// Full settings overlay: language, appearance, module settings, shortcut
/// recorder, embedded plugin manager, and update check.
class SettingsOverlay extends StatefulWidget {
  const SettingsOverlay({
    required this.controller,
    required this.registry,
    required this.onClose,
    required this.onOpenVault,
    required this.onReloadVault,
    this.onCheckUpdates,
    super.key,
  });

  final WorkspaceController controller;
  final ModuleRegistry registry;
  final VoidCallback onClose;
  final Future<void> Function() onOpenVault;
  final Future<void> Function() onReloadVault;
  final Future<void> Function()? onCheckUpdates;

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
  List<plugin_bridge.PluginInfo> _installedPlugins =
      const <plugin_bridge.PluginInfo>[];
  bool _pluginsGroupExpanded = true;
  String? _focusedPluginId;

  @override
  void initState() {
    super.initState();
    _dailyController = TextEditingController(
      text: widget.controller.dailyFolder,
    );
    _templatesController = TextEditingController(
      text: widget.controller.templatesFolder,
    );
    final pendingCategory = widget.controller.takePendingSettingsCategory();
    if (pendingCategory == 'ai' && isMcpSupportedPlatform) {
      _category = _SettingsCategory.ai;
    }
    widget.registry.settings.addListener(_onRegistryChanged);
    widget.registry.keybindings.addListener(_onRegistryChanged);
    unawaited(_loadAppVersion());
    unawaited(_loadInstalledPlugins());
  }

  Future<void> _loadInstalledPlugins() async {
    try {
      final plugins = await widget.controller.listPlugins();
      if (!mounted) return;
      setState(() => _installedPlugins = plugins);
    } catch (_) {
      // Plugin listing is best-effort in settings navigation.
    }
  }

  void _onRegistryChanged() {
    if (mounted) setState(() {});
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
    widget.registry.settings.removeListener(_onRegistryChanged);
    widget.registry.keybindings.removeListener(_onRegistryChanged);
    _dailyController.dispose();
    _templatesController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  bool _matchesQuery(List<String> terms) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    for (final term in terms) {
      if (term.toLowerCase().contains(q)) return true;
    }
    return false;
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.space5,
        AppTokens.space6,
        AppTokens.space5,
        AppTokens.space2,
      ),
      child: Text(
        title,
        style: AppTheme.ui(
          size: AppTokens.textMeta,
          weight: FontWeight.w600,
          color: AppTokens.inkSecondary,
        ),
      ),
    );
  }

  /// Obsidian-style 2-column setting row with whisper-quiet hairline divider.
  Widget _settingRow({
    required String title,
    String? description,
    required Widget control,
    bool showDivider = true,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space5,
            vertical: AppTokens.space3,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 400;
              final titleBlock = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTheme.ui(size: AppTokens.textBody)),
                  if (description != null && description.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkMuted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
              );
              if (narrow) {
                // Switches stay trailing on phones (consistent row grammar),
                // while wider controls flow under the description.
                if (control is Switch) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: titleBlock),
                      const SizedBox(width: AppTokens.space2),
                      control,
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleBlock,
                    const SizedBox(height: AppTokens.space2),
                    control,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: titleBlock),
                  const SizedBox(width: AppTokens.space4),
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: control,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            indent: AppTokens.space5,
            endIndent: AppTokens.space5,
            color: AppTokens.borderSubtle,
          ),
      ],
    );
  }

  Widget _row({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.symmetric(
      horizontal: AppTokens.space5,
      vertical: AppTokens.space3,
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
      case _SettingsCategory.ai:
        return l10n.settingsAi;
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
      case _SettingsCategory.ai:
        return LucideIcons.bot;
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
          ..write(l10n.settingsLanguageDesc)
          ..write(' ')
          ..write(l10n.languageSystem)
          ..write(' ')
          ..write(l10n.languageTurkish)
          ..write(' ')
          ..write(l10n.languageEnglish)
          ..write(' ')
          ..write(l10n.settingsCheckUpdates)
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
          ..write(l10n.settingsEditorSource)
          ..write(' ')
          ..write(l10n.settingsEditorDefaultView)
          ..write(' ')
          ..write(l10n.settingsEditorViewEdit)
          ..write(' ')
          ..write(l10n.settingsEditorViewReading)
          ..write(' ')
          ..write(l10n.settingsSpellcheck)
          ..write(' ')
          ..write(l10n.settingsSpellcheckDesc);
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
          ..write(l10n.settingsTrashSystem)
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
      case _SettingsCategory.ai:
        buffer
          ..write(' ')
          ..write(l10n.settingsAi)
          ..write(' ')
          ..write(l10n.settingsAiDesc)
          ..write(' ')
          ..write(l10n.mcpEnable)
          ..write(' ')
          ..write(l10n.mcpClients);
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
              ..write(field.label(l10n));
          }
        }
        break;
      case _SettingsCategory.plugins:
        buffer
          ..write(' ')
          ..write(l10n.pluginsTitle)
          ..write(' ')
          ..write(l10n.settingsPlugins)
          ..write(' ')
          ..write(l10n.settingsPluginCenterHint)
          ..write(' ')
          ..write(l10n.settingsOpenPluginManager);
        for (final plugin in _installedPlugins) {
          buffer
            ..write(' ')
            ..write(plugin.id)
            ..write(' ')
            ..write(plugin.name)
            ..write(' ')
            ..write(plugin.description)
            ..write(' ')
            ..write(plugin.author)
            ..write(' ')
            ..write(plugin.statusText)
            ..write(' ')
            ..write(plugin.permissions.join(' '))
            ..write(' ')
            ..write(plugin.error ?? '');
          for (final permission in plugin.permissions) {
            buffer
              ..write(' ')
              ..write(permission);
          }
          for (final command in plugin.commands) {
            buffer
              ..write(' ')
              ..write(command.title);
          }
          for (final view in plugin.views) {
            buffer
              ..write(' ')
              ..write(view.title);
          }
          buffer
            ..write(' ')
            ..write(plugin.settingsSchemaJson);
          try {
            final decoded = jsonDecode(plugin.settingsSchemaJson);
            if (decoded is Map<String, dynamic> && decoded['fields'] is List) {
              for (final field in decoded['fields'] as List) {
                if (field is Map) {
                  buffer
                    ..write(' ')
                    ..write(field['label'] ?? '')
                    ..write(' ')
                    ..write(field['key'] ?? '');
                }
              }
            }
          } catch (_) {}
        }
        break;
      case _SettingsCategory.about:
        buffer
          ..write(' ')
          ..write(l10n.settingsAboutText)
          ..write(' ')
          ..write(l10n.settingsCheckUpdates)
          ..write(' Locus ')
          ..write(_appVersion);
        break;
    }
    return buffer.toString().toLowerCase();
  }

  List<_SettingsCategory> _matchingCategories(AppLocalizations l10n) {
    final q = _query.trim().toLowerCase();
    final categories = isMcpSupportedPlatform
        ? _SettingsCategory.values
        : _SettingsCategory.values
              .where((category) => category != _SettingsCategory.ai)
              .toList(growable: false);
    if (q.isEmpty) return categories;
    return categories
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
        prefixIcon: const Icon(LucideIcons.search, size: AppTokens.iconXs),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 28,
          minHeight: 28,
        ),
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                tooltip: l10n.close,
                iconSize: AppTokens.iconXs,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _query = '');
                },
                icon: Icon(LucideIcons.x, color: AppTokens.inkMuted),
              ),
      ),
    );
  }

  List<plugin_bridge.PluginInfo> _sidebarPlugins(AppLocalizations l10n) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _installedPlugins;
    final matched = _installedPlugins.where((plugin) {
      final haystack = <String>[
        plugin.name,
        plugin.id,
        plugin.description,
        plugin.author,
        plugin.statusText,
        plugin.error ?? '',
        ...plugin.permissions,
        plugin.settingsSchemaJson,
        for (final command in plugin.commands) command.title,
        for (final view in plugin.views) view.title,
      ].join(' ').toLowerCase();
      return haystack.contains(q);
    }).toList(growable: false);
    if (matched.isNotEmpty) return matched;
    final categoryMatch = _categoryLabel(l10n, _SettingsCategory.plugins)
        .toLowerCase()
        .contains(q);
    return categoryMatch ? _installedPlugins : const <plugin_bridge.PluginInfo>[];
  }

  Widget _sidebarCategoryTile({
    required AppLocalizations l10n,
    required _SettingsCategory category,
    required bool active,
    required VoidCallback onTap,
    bool expandable = false,
    bool expanded = false,
    VoidCallback? onToggleExpand,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(
        horizontal: AppTokens.space2,
        vertical: 2,
      ),
      child: Material(
        color: active ? AppTokens.activeBg : Colors.transparent,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        child: InkWell(
          canRequestFocus: true,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          hoverColor: AppTokens.hoverBg,
          onTap: onTap,
          child: Semantics(
            button: true,
            selected: active,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space3,
                vertical: 9,
              ),
              child: Row(
                children: [
                  Icon(
                    _categoryIcon(category),
                    size: AppTokens.iconSm,
                    color: active
                        ? AppTokens.accentPrimary
                        : AppTokens.inkSecondary,
                  ),
                  const SizedBox(width: AppTokens.space2 + 2),
                  Expanded(
                    child: Text(
                      _categoryLabel(l10n, category),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        weight: active ? FontWeight.w600 : FontWeight.w500,
                        color: active
                            ? AppTokens.accentPrimary
                            : AppTokens.inkSecondary,
                      ),
                    ),
                  ),
                  if (expandable)
                    IconButton(
                      tooltip: expanded
                          ? l10n.collapseSection
                          : l10n.expandSection,
                      iconSize: AppTokens.iconXs,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      onPressed: onToggleExpand,
                      icon: Icon(
                        expanded
                            ? LucideIcons.chevronDown
                            : LucideIcons.chevronRight,
                        color: AppTokens.inkMuted,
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

  Widget _sidebarPluginTile(
    plugin_bridge.PluginInfo plugin,
    bool active,
    VoidCallback onTap,
  ) {
    return Padding(
      padding: const EdgeInsets.only(left: AppTokens.space5, right: AppTokens.space2),
      child: Material(
        color: active ? AppTokens.activeBg : Colors.transparent,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        child: InkWell(
          canRequestFocus: true,
          key: ValueKey<String>('settings-plugin-${plugin.id}'),
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          hoverColor: AppTokens.hoverBg,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: 7,
            ),
            child: Row(
              children: [
                Icon(
                  plugin.error != null
                      ? LucideIcons.triangleAlert
                      : LucideIcons.puzzle,
                  size: AppTokens.iconXs,
                  color: plugin.error != null
                      ? AppTokens.signalRec
                      : AppTokens.inkMuted,
                ),
                const SizedBox(width: AppTokens.space2),
                Expanded(
                  child: Text(
                    plugin.name.isEmpty ? plugin.id : plugin.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: active ? FontWeight.w600 : FontWeight.w500,
                      color: active
                          ? AppTokens.accentPrimary
                          : AppTokens.inkSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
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
    if (active == _SettingsCategory.plugins) {
      return PluginManagerOverlay(
        key: ValueKey<String>('settings-plugins-${_focusedPluginId ?? 'all'}'),
        controller: controller,
        onClose: widget.onClose,
        embedded: true,
        focusPluginId: _focusedPluginId,
        onPluginsChanged: () => unawaited(_loadInstalledPlugins()),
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
      840.0,
    );
    final touch = isTouchLayout(context);
    final fullScreen = viewportWidth < 600;
    return Material(
      color: Colors.transparent,
      child: Container(
        width: fullScreen ? null : overlayWidth,
        constraints: fullScreen
            ? const BoxConstraints.expand()
            : const BoxConstraints(maxHeight: 680),
        decoration: BoxDecoration(
          color: AppTokens.overlay,
          borderRadius: BorderRadius.circular(
            fullScreen ? 0 : AppTokens.radiusLg,
          ),
          border: fullScreen
              ? null
              : Border.all(color: AppTokens.borderSubtle, width: 1),
          boxShadow: fullScreen ? null : AppTheme.elevatedShadow(),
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
              padding: const EdgeInsets.symmetric(horizontal: AppTokens.space5),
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
                  Icon(
                    LucideIcons.settings,
                    size: AppTokens.iconSm,
                    color: AppTokens.inkSecondary,
                  ),
                  const SizedBox(width: AppTokens.space2 + 2),
                  Expanded(
                    child: Text(
                      l10n.settingsTitle,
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
                    constraints: const BoxConstraints(
                      minWidth: kMinTouchTarget,
                      minHeight: kMinTouchTarget,
                    ),
                    onPressed: widget.onClose,
                    icon: Icon(LucideIcons.x, color: AppTokens.inkSecondary),
                  ),
                ],
              ),
            ),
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
                            AppTokens.space4,
                            AppTokens.space3,
                            AppTokens.space4,
                            AppTokens.space3,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildSearchField(l10n),
                              const SizedBox(height: AppTokens.space2),
                              ShaderMask(
                                shaderCallback: (bounds) => LinearGradient(
                                  begin: Alignment.centerLeft,
                                  end: Alignment.centerRight,
                                  colors: const <Color>[
                                    Colors.white,
                                    Colors.white,
                                    Colors.transparent,
                                  ],
                                  stops: const <double>[0.0, 0.94, 1.0],
                                ).createShader(bounds),
                                blendMode: BlendMode.dstIn,
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.only(
                                    right: AppTokens.space5,
                                  ),
                                  child: Row(
                                    children: [
                                      for (final category in matching) ...[
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            right: AppTokens.space1 + 2,
                                          ),
                                          child: _choiceChip(
                                            _categoryLabel(l10n, category),
                                            active == category,
                                            () => setState(() {
                                              _category = category;
                                              if (category !=
                                                  _SettingsCategory.plugins) {
                                                _focusedPluginId = null;
                                              }
                                            }),
                                          ),
                                        ),
                                        if (category ==
                                                _SettingsCategory.plugins &&
                                            active ==
                                                _SettingsCategory.plugins)
                                          for (final plugin
                                              in _sidebarPlugins(l10n))
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                right: AppTokens.space1 + 2,
                                              ),
                                              child: _choiceChip(
                                                plugin.name.isEmpty
                                                    ? plugin.id
                                                    : plugin.name,
                                                _focusedPluginId == plugin.id,
                                                () => setState(() {
                                                  _focusedPluginId = plugin.id;
                                                  _searchController.clear();
                                                  _query = '';
                                                }),
                                              ),
                                            ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Divider(height: 1, color: AppTokens.borderSubtle),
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
                        width: 220,
                        decoration: BoxDecoration(
                          color: AppTokens.surface,
                          border: Border(
                            right: BorderSide(
                              color: AppTokens.borderSubtle,
                              width: 0.75,
                            ),
                          ),
                        ),
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                AppTokens.space3,
                                AppTokens.space3,
                                AppTokens.space3,
                                AppTokens.space2,
                              ),
                              child: _buildSearchField(l10n),
                            ),
                            Expanded(
                              child: ListView(
                                padding: const EdgeInsets.symmetric(
                                  vertical: AppTokens.space1,
                                ),
                                children: [
                                  for (final category in matching) ...[
                                    _sidebarCategoryTile(
                                      l10n: l10n,
                                      category: category,
                                      active: active == category,
                                      expandable:
                                          category == _SettingsCategory.plugins,
                                      expanded: _pluginsGroupExpanded,
                                      onToggleExpand: () => setState(
                                        () => _pluginsGroupExpanded =
                                            !_pluginsGroupExpanded,
                                      ),
                                      onTap: () => setState(() {
                                        _category = category;
                                        if (category !=
                                            _SettingsCategory.plugins) {
                                          _focusedPluginId = null;
                                        }
                                      }),
                                    ),
                                    if (category ==
                                            _SettingsCategory.plugins &&
                                        _pluginsGroupExpanded)
                                      for (final plugin
                                          in _sidebarPlugins(l10n))
                                        _sidebarPluginTile(
                                          plugin,
                                          _category ==
                                                  _SettingsCategory.plugins &&
                                              _focusedPluginId == plugin.id,
                                          () => setState(() {
                                            _category =
                                                _SettingsCategory.plugins;
                                            _focusedPluginId = plugin.id;
                                            _searchController.clear();
                                            _query = '';
                                          }),
                                        ),
                                  ],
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
        return [
          McpSettingsSection(controller: widget.controller),
        ];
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

  bool _isHandledByController(String key) =>
      key == 'daily-notes.folder' || key == 'templates.folder';

  Future<void> _confirmDeleteCustomTheme(
    BuildContext context,
    AppLocalizations l10n,
    LocusPalette palette,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(l10n.settingsThemeDelete),
        content: Text(
          l10n.settingsThemeDeleteConfirm(palette.name),
          style: AppTheme.ui(
            size: AppTokens.textMeta,
            color: AppTokens.inkSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: AppTheme.destructiveButtonStyle(),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.settingsThemeDelete),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await widget.controller.deleteCustomTheme(palette.id);
    }
  }

  Widget _choiceChip(String label, bool selected, VoidCallback onTap) {
    final touch = isTouchLayout(context);
    return Material(
      color: selected
          ? AppTokens.activeBg
          : AppTokens.elevated.withValues(alpha: 0.65),
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: touch ? kMinTouchTarget : 30),
          padding: EdgeInsets.symmetric(
            horizontal: AppTokens.space3,
            vertical: touch ? AppTokens.space2 : AppTokens.space1 + 2,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  softWrap: true,
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    color: selected
                        ? AppTokens.accentPrimary
                        : AppTokens.inkSecondary,
                    weight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSchemaField(
    SettingField field,
    ModuleRegistry registry,
    AppLocalizations l10n, {
    VoidCallback? onChanged,
  }) {
    void changed() {
      onChanged?.call();
      setState(() {});
    }

    switch (field.kind) {
      case SettingKind.toggle:
        final value = registry.settings.getBool(
          field.key,
          fallback: field.defaultValue == true,
        );
        return _settingRow(
          title: field.label(l10n),
          control: Switch(
            value: value,
            onChanged: (next) {
              registry.settings.set(field.key, next);
              changed();
            },
          ),
        );
      case SettingKind.dropdown:
        final current = registry.settings.getString(
          field.key,
          fallback: field.defaultValue?.toString() ?? '',
        );
        final safeValue = field.options.contains(current)
            ? current
            : (field.options.isNotEmpty ? field.options.first : null);
        return _settingRow(
          title: field.label(l10n),
          control: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 200),
            child: DropdownButton<String>(
              isExpanded: true,
              dropdownColor: AppTokens.overlay,
              value: safeValue,
              items: [
                for (final option in field.options)
                  DropdownMenuItem<String>(
                    value: option,
                    child: Text(
                      field.optionLabelBuilder?.call(l10n, option) ?? option,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.ui(size: AppTokens.textMeta),
                    ),
                  ),
              ],
              onChanged: (value) {
                if (value != null) {
                  registry.settings.set(field.key, value);
                  changed();
                }
              },
            ),
          ),
        );
      case SettingKind.number:
        final value = registry.settings.getInt(
          field.key,
          fallback: (field.defaultValue as num?)?.toInt() ?? 0,
        );
        return _settingRow(
          title: field.label(l10n),
          control: SizedBox(
            width: 140,
            child: TextFormField(
              key: ValueKey<String>('setting-num-${field.key}'),
              initialValue: '$value',
              style: AppTheme.ui(size: AppTokens.textMeta),
              decoration: const InputDecoration(isDense: true),
              onChanged: (text) {
                final parsed = int.tryParse(text.trim());
                if (parsed != null) registry.settings.set(field.key, parsed);
              },
            ),
          ),
        );
      case SettingKind.text:
        final value = registry.settings.getString(
          field.key,
          fallback: field.defaultValue?.toString() ?? '',
        );
        return _settingRow(
          title: field.label(l10n),
          control: SizedBox(
            width: 200,
            child: TextFormField(
              key: ValueKey<String>('setting-${field.key}'),
              initialValue: value,
              style: AppTheme.ui(size: AppTokens.textMeta),
              decoration: const InputDecoration(isDense: true),
              onChanged: (text) =>
                  registry.settings.set(field.key, text.trim()),
            ),
          ),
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          hoverColor: AppTokens.hoverBg,
          onTap: () => _editShortcut(context, registry, command, l10n),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space5,
              vertical: AppTokens.space3,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    command.label(l10n),
                    style: AppTheme.ui(size: AppTokens.textMeta),
                  ),
                ),
                if (bindings.isEmpty)
                  Text(
                    '—',
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkMuted,
                      tabular: true,
                    ),
                  )
                else
                  Wrap(
                    spacing: 4,
                    children: [
                      for (final b in bindings)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppTokens.elevated,
                            border: Border.all(color: AppTokens.borderSubtle),
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusXs,
                            ),
                          ),
                          child: Text(
                            KeyChord.format(b),
                            style: AppTheme.mono(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        Divider(
          height: 1,
          indent: AppTokens.space5,
          endIndent: AppTokens.space5,
          color: AppTokens.borderSubtle,
        ),
      ],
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
    final result = await showDialog<_ShortcutRecorderResult>(
      context: context,
      builder: (_) => _ShortcutRecorderDialog(
        command: command,
        initialChord: current,
        registry: registry,
        l10n: l10n,
      ),
    );
    if (result == null) return;
    if (result.resetToDefault) {
      registry.keybindings.reset(command.id);
      if (mounted) setState(() {});
      return;
    }
    final chords = result.chordText
        .split(',')
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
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
    final touch = isTouchLayout(context);
    final enabled = registry.isEnabled(module.id);
    final requiredBy = registry.modules
        .where(
          (other) =>
              registry.isEnabled(other.id) &&
              other.requires.contains(module.id),
        )
        .map((other) => other.nameBuilder(l10n))
        .toList();
    final schema = registry.settingsSchemas[module.id];
    final hasSettings = schema != null && schema.fields.isNotEmpty;
    final moduleCommands = registry.commands.commands
        .where((command) => command.moduleId == module.id)
        .toList(growable: false);
    final moduleViews = registry.viewTypes.values
        .where((view) => view.moduleId == module.id)
        .length;
    final controllerManaged =
        hasSettings &&
        schema.fields.every((field) => _isHandledByController(field.key));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space5,
            vertical: AppTokens.space3,
          ),
          child: Row(
            children: [
              Icon(
                module.icon ?? LucideIcons.puzzle,
                size: AppTokens.iconSm,
                color: AppTokens.inkSecondary,
              ),
              const SizedBox(width: AppTokens.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      module.nameBuilder(l10n),
                      style: AppTheme.ui(size: AppTokens.textBody),
                    ),
                    if (module.descriptionBuilder != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          module.descriptionBuilder!(l10n),
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            color: AppTokens.inkMuted,
                            height: 1.4,
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        [
                          l10n.settingsModuleContributions(
                            moduleCommands.length,
                            moduleViews,
                          ),
                          if (!hasSettings) l10n.settingsModuleNoSettings,
                        ].join(' · '),
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          color: AppTokens.inkMuted,
                          tabular: true,
                        ),
                      ),
                    ),
                    if (requiredBy.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          l10n.settingsModuleRequiredBy(requiredBy.join(', ')),
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            color: AppTokens.statusWarn,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (hasSettings)
                IconButton(
                  key: ValueKey<String>('module-settings-${module.id}'),
                  tooltip: l10n.settingsModuleSettings,
                  iconSize: AppTokens.iconSm,
                  padding: EdgeInsets.zero,
                  constraints: BoxConstraints.tightFor(
                    width: touch ? kMinTouchTarget : 36,
                    height: touch ? kMinTouchTarget : 36,
                  ),
                  onPressed: () {
                    if (controllerManaged) {
                      setState(() {
                        _searchController.clear();
                        _query = '';
                        _category = _SettingsCategory.files;
                      });
                      return;
                    }
                    _showModuleSettings(context, registry, module, schema, l10n);
                  },
                  icon: Icon(
                    LucideIcons.settings,
                    color: AppTokens.inkSecondary,
                  ),
                ),
              if (moduleCommands.isNotEmpty || moduleViews > 0)
                IconButton(
                  key: ValueKey<String>('module-commands-${module.id}'),
                  tooltip: l10n.settingsModuleCommands,
                  iconSize: AppTokens.iconSm,
                  padding: EdgeInsets.zero,
                  constraints: BoxConstraints.tightFor(
                    width: touch ? kMinTouchTarget : 36,
                    height: touch ? kMinTouchTarget : 36,
                  ),
                  onPressed: () => _showModuleCommands(
                    context,
                    registry,
                    module,
                    moduleCommands,
                    l10n,
                  ),
                  icon: Icon(
                    LucideIcons.terminal,
                    color: AppTokens.inkSecondary,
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
        ),
        Divider(
          height: 1,
          indent: AppTokens.space5,
          endIndent: AppTokens.space5,
          color: AppTokens.borderSubtle,
        ),
      ],
    );
  }

  Future<void> _showModuleSettings(
    BuildContext context,
    ModuleRegistry registry,
    LocusModule module,
    SettingsSchema schema,
    AppLocalizations l10n,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: AppTokens.overlay,
          title: Text(
            module.nameBuilder(l10n),
            style: AppTheme.ui(
              size: AppTokens.textSection,
              weight: FontWeight.w600,
            ),
          ),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final field in schema.fields)
                    _buildSchemaField(
                      field,
                      registry,
                      l10n,
                      onChanged: () => setDialogState(() {}),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.close),
            ),
          ],
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _showModuleCommands(
    BuildContext context,
    ModuleRegistry registry,
    LocusModule module,
    List<AppCommand> commands,
    AppLocalizations l10n,
  ) async {
    final buttonStyle = TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.space2,
        vertical: AppTokens.space1,
      ),
      minimumSize: const Size(32, 32),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    final result = await showDialog<Object>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(
          l10n.settingsModuleCommandsFor(module.nameBuilder(l10n)),
          style: AppTheme.ui(
            size: AppTokens.textSection,
            weight: FontWeight.w600,
          ),
        ),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final command in commands)
                  InkWell(
                    key: ValueKey<String>('module-command-${command.id}'),
                    hoverColor: AppTokens.hoverBg,
                    onTap: () => Navigator.of(dialogContext).pop(command),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppTokens.space2,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              command.label(l10n),
                              style: AppTheme.ui(
                                size: AppTokens.textMeta,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppTokens.space2),
                          Wrap(
                            spacing: 4,
                            children: [
                              for (final binding in registry.keybindings
                                  .bindingsFor(command.id))
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTokens.elevated,
                                    border: Border.all(
                                      color: AppTokens.borderSubtle,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      AppTokens.radiusXs,
                                    ),
                                  ),
                                  child: Text(
                                    KeyChord.format(binding),
                                    style: AppTheme.mono(
                                      size: AppTokens.textKicker,
                                      color: AppTokens.inkSecondary,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            style: buttonStyle,
            onPressed: () => Navigator.of(dialogContext).pop('hotkeys'),
            child: Text(
              l10n.settingsOpenInHotkeys,
              style: AppTheme.ui(size: AppTokens.textMeta),
            ),
          ),
          TextButton(
            style: buttonStyle,
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.close),
          ),
        ],
      ),
    );
    if (!mounted || !context.mounted) return;
    if (result == 'hotkeys') {
      final name = module.nameBuilder(l10n);
      _searchController.text = name;
      setState(() {
        _query = name;
        _category = _SettingsCategory.hotkeys;
      });
    } else if (result is AppCommand) {
      await _editShortcut(context, registry, result, l10n);
    }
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
    final touch = isTouchLayout(context);
    return InkWell(
      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      hoverColor: AppTokens.hoverBg,
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppTokens.duration(
          AppTokens.motionMicro,
          reducedMotion: MediaQuery.disableAnimationsOf(context),
        ),
        curve: AppTokens.curveStandard,
        padding: const EdgeInsets.all(AppTokens.space3),
        decoration: BoxDecoration(
          color: selected ? AppTokens.activeBg : AppTokens.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border.all(
            color: selected ? AppTokens.accentPrimary : AppTokens.borderSubtle,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final color in swatches)
              Container(
                width: 11,
                height: 11,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppTokens.borderSubtle,
                    width: 0.75,
                  ),
                ),
              ),
            const SizedBox(width: 4),
            Text(
              label,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                weight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? AppTokens.inkPrimary : AppTokens.inkSecondary,
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: AppTokens.space2),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTokens.elevated.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                ),
                child: Text(
                  badge,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    weight: FontWeight.w500,
                    color: AppTokens.inkMuted,
                    tabular: true,
                  ),
                ),
              ),
            ],
            if (onDelete != null) ...[
              const SizedBox(width: AppTokens.space1),
              IconButton(
                tooltip: deleteTooltip ?? '',
                iconSize: AppTokens.iconXs,
                padding: EdgeInsets.zero,
                constraints: BoxConstraints(
                  minWidth: touch ? 36 : 24,
                  minHeight: touch ? 36 : 24,
                ),
                onPressed: onDelete,
                icon: Icon(LucideIcons.trash2, color: AppTokens.inkMuted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ShortcutRecorderResult {
  const _ShortcutRecorderResult({
    this.chordText = '',
    this.resetToDefault = false,
  });

  final String chordText;
  final bool resetToDefault;
}

class _ShortcutRecorderDialog extends StatefulWidget {
  const _ShortcutRecorderDialog({
    required this.command,
    required this.initialChord,
    required this.registry,
    required this.l10n,
  });

  final AppCommand command;
  final String initialChord;
  final ModuleRegistry registry;
  final AppLocalizations l10n;

  @override
  State<_ShortcutRecorderDialog> createState() =>
      _ShortcutRecorderDialogState();
}

class _ShortcutRecorderDialogState extends State<_ShortcutRecorderDialog> {
  late String _captured;
  String? _conflictCommandLabel;

  @override
  void initState() {
    super.initState();
    _captured = widget.initialChord;
    _checkConflict(_captured);
  }

  bool _isModifierKey(LogicalKeyboardKey key) {
    return key == LogicalKeyboardKey.control ||
        key == LogicalKeyboardKey.controlLeft ||
        key == LogicalKeyboardKey.controlRight ||
        key == LogicalKeyboardKey.shift ||
        key == LogicalKeyboardKey.shiftLeft ||
        key == LogicalKeyboardKey.shiftRight ||
        key == LogicalKeyboardKey.alt ||
        key == LogicalKeyboardKey.altLeft ||
        key == LogicalKeyboardKey.altRight ||
        key == LogicalKeyboardKey.meta ||
        key == LogicalKeyboardKey.metaLeft ||
        key == LogicalKeyboardKey.metaRight;
  }

  void _checkConflict(String chordText) {
    _conflictCommandLabel = null;
    final parsed = KeyChord.parse(chordText.trim());
    if (parsed == null) return;
    final formatted = KeyChord.format(parsed);
    for (final other in widget.registry.commands.commands) {
      if (other.id == widget.command.id) continue;
      final bindings = widget.registry.keybindings.bindingsFor(other.id);
      if (bindings.any((b) => KeyChord.format(b) == formatted)) {
        _conflictCommandLabel = other.label(widget.l10n);
        return;
      }
    }
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }
    if (_isModifierKey(key)) return KeyEventResult.handled;

    final hardware = HardwareKeyboard.instance;
    final activator = SingleActivator(
      key,
      control: hardware.isControlPressed,
      shift: hardware.isShiftPressed,
      alt: hardware.isAltPressed,
      meta: hardware.isMetaPressed,
    );
    final formatted = KeyChord.format(activator);
    if (KeyChord.parse(formatted) != null) {
      setState(() {
        _captured = formatted;
        _checkConflict(_captured);
      });
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    return AlertDialog(
      backgroundColor: AppTokens.overlay,
      title: Text(l10n.shortcutEditTitle),
      content: Focus(
        autofocus: true,
        onKeyEvent: _handleKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.command.label(l10n),
              style: AppTheme.ui(
                size: AppTokens.textBody,
                weight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppTokens.space2),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space3,
                vertical: AppTokens.space3,
              ),
              decoration: BoxDecoration(
                color: AppTokens.surface,
                border: Border.all(color: AppTokens.accentPrimary, width: 1.5),
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              ),
              child: Text(
                _captured.isEmpty ? l10n.shortcutPressKeys : _captured,
                textAlign: TextAlign.center,
                style: AppTheme.mono(
                  size: AppTokens.textBody,
                  color: _captured.isEmpty
                      ? AppTokens.inkMuted
                      : AppTokens.inkPrimary,
                ),
              ),
            ),
            if (_conflictCommandLabel != null) ...[
              const SizedBox(height: AppTokens.space2),
              Text(
                l10n.shortcutConflictWarning(_conflictCommandLabel!),
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.statusWarn,
                ),
              ),
            ],
            const SizedBox(height: AppTokens.space2),
            Wrap(
              spacing: AppTokens.space2,
              children: [
                TextButton(
                  onPressed: () => setState(() {
                    _captured = '';
                    _conflictCommandLabel = null;
                  }),
                  child: Text(l10n.shortcutClear),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context)
                      .pop(const _ShortcutRecorderResult(resetToDefault: true)),
                  child: Text(l10n.shortcutResetSingle),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.of(context)
                  .pop(_ShortcutRecorderResult(chordText: _captured)),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
