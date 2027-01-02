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
import 'locus_ui.dart';
import 'mcp_settings_section.dart';
import 'plugin_manager.dart';
import 'responsive_utils.dart';

part 'settings_sections.dart';
part 'settings_controls.dart';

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
    final matched = _installedPlugins
        .where((plugin) {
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
        })
        .toList(growable: false);
    if (matched.isNotEmpty) return matched;
    final categoryMatch = _categoryLabel(
      l10n,
      _SettingsCategory.plugins,
    ).toLowerCase().contains(q);
    return categoryMatch
        ? _installedPlugins
        : const <plugin_bridge.PluginInfo>[];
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
      padding: const EdgeInsets.only(
        left: AppTokens.space5,
        right: AppTokens.space2,
      ),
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
                                            active == _SettingsCategory.plugins)
                                          for (final plugin in _sidebarPlugins(
                                            l10n,
                                          ))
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
                                    if (category == _SettingsCategory.plugins &&
                                        _pluginsGroupExpanded)
                                      for (final plugin in _sidebarPlugins(
                                        l10n,
                                      ))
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

  void _updateState(VoidCallback fn) => setState(fn);
}
