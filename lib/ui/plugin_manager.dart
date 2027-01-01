import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/bridge/generated/api/plugin_api.dart' as plugin_bridge;
import '../core/bundled_plugins.dart';
import '../core/plugin_installer.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'responsive_utils.dart';

/// Renders a plugin's declarative UI schema using native Flutter widgets.
class PluginViewPanel extends StatefulWidget {
  const PluginViewPanel({
    required this.pluginId,
    required this.viewId,
    required this.schemaJson,
    required this.onEvent,
    super.key,
  });

  final String pluginId;
  final String viewId;
  final String schemaJson;
  final Future<void> Function(Map<String, dynamic> event) onEvent;

  @override
  State<PluginViewPanel> createState() => _PluginViewPanelState();
}

class _PluginViewPanelState extends State<PluginViewPanel> {
  final Map<String, dynamic> _values = <String, dynamic>{};
  final Map<String, TextEditingController> _controllers =
      <String, TextEditingController>{};

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _emit(Map<String, dynamic> event) async {
    await widget.onEvent(<String, dynamic>{
      ...event,
      'values': Map<String, dynamic>.of(_values),
    });
  }

  Widget _renderNode(dynamic raw, {int depth = 0}) {
    if (depth > 20 || raw is! Map) return const SizedBox.shrink();
    final node = Map<String, dynamic>.from(raw);
    final type = node['type']?.toString() ?? 'text';
    switch (type) {
      case 'column':
        final children = node['children'];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final child
                in (children is List ? children : const <dynamic>[]))
              Padding(
                padding: const EdgeInsets.only(bottom: AppTokens.space2),
                child: _renderNode(child, depth: depth + 1),
              ),
          ],
        );
      case 'row':
        final children = node['children'];
        return Wrap(
          spacing: AppTokens.space2,
          runSpacing: AppTokens.space2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final child
                in (children is List ? children : const <dynamic>[]))
              _renderNode(child, depth: depth + 1),
          ],
        );
      case 'heading':
        return Text(
          node['text']?.toString() ?? '',
          style: AppTheme.heading(size: AppTokens.textSection),
        );
      case 'markdown':
        return MarkdownBody(
          data: node['text']?.toString() ?? '',
          selectable: true,
          styleSheet: MarkdownStyleSheet(
            p: AppTheme.ui(
              size: AppTokens.textBody,
              color: AppTokens.inkSecondary,
              height: 1.45,
            ),
            code: AppTheme.mono(size: AppTokens.textMeta),
            codeblockDecoration: BoxDecoration(
              color: AppTokens.codeBg,
              borderRadius: BorderRadius.circular(AppTokens.radiusXs),
            ),
          ),
        );
      case 'text':
        return Text(
          node['text']?.toString() ?? '',
          style: AppTheme.ui(
            size: AppTokens.textBody,
            color: AppTokens.inkSecondary,
            height: 1.45,
          ),
        );
      case 'code':
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppTokens.space3),
          decoration: BoxDecoration(
            color: AppTokens.codeBg,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            border: Border.all(color: AppTokens.borderSubtle),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SelectableText(
              node['text']?.toString() ?? '',
              style: AppTheme.mono(size: AppTokens.textMeta),
            ),
          ),
        );
      case 'list':
        final items = node['items'];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final item in (items is List ? items : const <dynamic>[]))
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  '• ${item.toString()}',
                  style: AppTheme.ui(
                    size: AppTokens.textMeta,
                    color: AppTokens.inkSecondary,
                  ),
                ),
              ),
          ],
        );
      case 'table':
        final columns = (node['columns'] as List<dynamic>? ?? const <dynamic>[])
            .map((c) => c.toString())
            .toList();
        final rows = node['rows'] as List<dynamic>? ?? const <dynamic>[];
        if (columns.isEmpty) return const SizedBox.shrink();
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowHeight: 32,
            dataRowMinHeight: 28,
            dataRowMaxHeight: 40,
            columns: [
              for (final column in columns)
                DataColumn(
                  label: Text(
                    column,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
            rows: [
              for (final row in rows)
                DataRow(
                  cells: [
                    for (var i = 0; i < columns.length; i++)
                      DataCell(
                        Text(
                          (row is List && i < row.length)
                              ? row[i].toString()
                              : '',
                          style: AppTheme.ui(size: AppTokens.textMeta),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        );
      case 'button':
        final id = node['id']?.toString() ?? '';
        return OutlinedButton(
          onPressed: () => _emit(<String, dynamic>{'type': 'click', 'id': id}),
          child: Text(node['text']?.toString() ?? id),
        );
      case 'input':
        final id = node['id']?.toString() ?? '';
        if (!_values.containsKey(id) && node['value'] != null) {
          _values[id] = node['value'];
        }
        final controller = _controllers.putIfAbsent(
          id,
          () => TextEditingController(
            text: (_values[id] ?? node['value'] ?? '').toString(),
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (node['label'] != null)
              Text(
                node['label'].toString(),
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                ),
              ),
            TextField(
              style: AppTheme.ui(size: AppTokens.textMeta),
              controller: controller,
              onChanged: (value) => _values[id] = value,
              decoration: InputDecoration(
                hintText: node['placeholder']?.toString(),
              ),
            ),
          ],
        );
      case 'select':
        final id = node['id']?.toString() ?? '';
        final options = (node['options'] as List<dynamic>? ?? const <dynamic>[])
            .map((o) => o.toString())
            .toSet()
            .toList();
        final current =
            (_values[id] ??
                    node['value'] ??
                    (options.isNotEmpty ? options.first : ''))
                .toString();
        final safeValue = options.contains(current)
            ? current
            : (options.isNotEmpty ? options.first : null);
        return Wrap(
          spacing: AppTokens.space2,
          runSpacing: AppTokens.space1,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (node['label'] != null)
              Text(
                node['label'].toString(),
                style: AppTheme.ui(size: AppTokens.textMeta),
              ),
            DropdownButton<String>(
              value: safeValue,
              dropdownColor: AppTokens.overlay,
              items: [
                for (final option in options)
                  DropdownMenuItem<String>(
                    value: option,
                    child: Text(
                      option,
                      style: AppTheme.ui(size: AppTokens.textMeta),
                    ),
                  ),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() => _values[id] = value);
                _emit(<String, dynamic>{
                  'type': 'change',
                  'id': id,
                  'value': value,
                });
              },
            ),
          ],
        );
      case 'toggle':
        final id = node['id']?.toString() ?? '';
        final checked = (_values[id] ?? node['value'] ?? false) == true;
        return Wrap(
          spacing: AppTokens.space2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              node['label']?.toString() ?? id,
              style: AppTheme.ui(size: AppTokens.textMeta),
            ),
            Switch(
              value: checked,
              onChanged: (value) {
                setState(() => _values[id] = value);
                _emit(<String, dynamic>{
                  'type': 'change',
                  'id': id,
                  'value': value,
                });
              },
            ),
          ],
        );
      default:
        return Text(
          node['text']?.toString() ?? '',
          style: AppTheme.ui(
            size: AppTokens.textMeta,
            color: AppTokens.inkMuted,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    Map<String, dynamic> schema = const <String, dynamic>{};
    try {
      final decoded = jsonDecode(widget.schemaJson);
      if (decoded is Map<String, dynamic>) schema = decoded;
    } catch (_) {
      schema = const <String, dynamic>{};
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppTokens.space4),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        border: Border.all(color: AppTokens.borderSubtle),
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      ),
      child: schema.isEmpty
          ? Text(
              AppLocalizations.of(context)?.panelEmpty ?? '',
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                color: AppTokens.inkMuted,
              ),
            )
          : _renderNode(schema),
    );
  }
}

enum _PluginManagerTab { installed, catalog }

/// Plugin manager overlay: discovery, permission approval, commands, views,
/// settings schema and logs. Supports standalone modal or embedded tab mode.
class PluginManagerOverlay extends StatefulWidget {
  const PluginManagerOverlay({
    required this.controller,
    required this.onClose,
    this.onPluginsChanged,
    this.embedded = false,
    this.focusPluginId,
    super.key,
  });

  final WorkspaceController controller;
  final VoidCallback onClose;
  final VoidCallback? onPluginsChanged;
  final bool embedded;
  final String? focusPluginId;

  @override
  State<PluginManagerOverlay> createState() => _PluginManagerOverlayState();
}

class _PluginManagerOverlayState extends State<PluginManagerOverlay> {
  List<plugin_bridge.PluginInfo> _plugins = const <plugin_bridge.PluginInfo>[];
  bool _loading = true;
  String? _error;
  String? _openViewKey;
  final Set<String> _expandedSettings = <String>{};
  _PluginManagerTab _tab = _PluginManagerTab.installed;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _autoUpdateChecked = false;
  final Map<String, Map<String, dynamic>> _pluginData =
      <String, Map<String, dynamic>>{};
  final Map<String, GlobalKey> _pluginKeys = <String, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    final focus = widget.focusPluginId;
    if (focus != null && focus.isNotEmpty) {
      _expandedSettings.add(focus);
    }
    _load();
  }

  @override
  void didUpdateWidget(covariant PluginManagerOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final focus = widget.focusPluginId;
    if (focus != null &&
        focus.isNotEmpty &&
        focus != oldWidget.focusPluginId) {
      _expandedSettings.add(focus);
      _tab = _PluginManagerTab.installed;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToFocusedPlugin();
      });
    }
  }

  void _scrollToFocusedPlugin() {
    final focus = widget.focusPluginId;
    if (focus == null) return;
    final target = _pluginKeys[focus]?.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      alignment: 0.05,
      duration: const Duration(milliseconds: 180),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool reload = false}) async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final plugins = reload
          ? await widget.controller.reloadPlugins()
          : await widget.controller.listPlugins();
      final dataMap = <String, Map<String, dynamic>>{};
      for (final plugin in plugins) {
        if (plugin.settingsSchemaJson.trim().isEmpty) continue;
        try {
          final raw = await widget.controller.pluginGetData(plugin.id);
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            dataMap[plugin.id] = decoded;
          } else {
            dataMap[plugin.id] = <String, dynamic>{};
          }
        } catch (_) {
          dataMap[plugin.id] = <String, dynamic>{};
        }
      }
      if (!mounted) return;
      setState(() {
        _plugins = plugins;
        _pluginData
          ..clear()
          ..addAll(dataMap);
        _loading = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToFocusedPlugin();
      });
      if (!_autoUpdateChecked && widget.controller.pluginAutoUpdateCheck) {
        _autoUpdateChecked = true;
        final outdated = plugins
            .where(
              (plugin) => BundledPlugins.hasUpdate(plugin.id, plugin.version),
            )
            .toList(growable: false);
        if (outdated.isNotEmpty) {
          for (final plugin in outdated) {
            await BundledPlugins.installToVault(plugin.id, widget.controller);
          }
          widget.onPluginsChanged?.call();
          if (mounted) await _load(reload: true);
        }
      }
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = err.toString();
        _loading = false;
      });
    }
  }

  Future<void> _togglePlugin(
    plugin_bridge.PluginInfo plugin,
    bool enabled,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    List<String>? permissions;
    if (enabled) {
      final alreadyApproved = plugin.permissions.every(
        (p) => plugin.approvedPermissions.contains(p),
      );
      if (plugin.permissions.isEmpty || alreadyApproved) {
        permissions = plugin.permissions;
      } else {
        permissions = await showDialog<List<String>>(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: AppTokens.overlay,
            title: Text(l10n.pluginApproveTitle),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280, maxWidth: 380),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.pluginApproveBody(plugin.name),
                      style: AppTheme.ui(size: AppTokens.textMeta),
                    ),
                    const SizedBox(height: AppTokens.space2),
                    for (final permission in plugin.permissions)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '• $permission',
                          style: AppTheme.ui(
                            size: AppTokens.textMeta,
                            color: AppTokens.inkSecondary,
                            tabular: true,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(plugin.permissions),
                child: Text(l10n.pluginApprove),
              ),
            ],
          ),
        );
        if (permissions == null) return;
      }
    }
    try {
      await widget.controller.setPluginEnabled(
        plugin.id,
        enabled,
        permissions: permissions,
      );
    } catch (err) {
      if (mounted) {
        setState(() => _error = '$err');
      }
    }
    await _load();
    widget.onPluginsChanged?.call();
  }

  Future<void> _runCommand(
    plugin_bridge.PluginInfo plugin,
    String commandId,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      final result = await widget.controller.invokePluginCommand(
        plugin.id,
        commandId,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTokens.overlay,
            content: Text(
              result,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                tabular: true,
              ),
            ),
          ),
        );
      }
    } catch (err) {
      if (mounted) {
        setState(() => _error = '${l10n.errorTitle}: $err');
      }
    }
    await _load();
  }

  Future<void> _installFromFolder() async {
    final l10n = AppLocalizations.of(context)!;
    final path = await getDirectoryPath();
    if (path == null || path.trim().isEmpty || !mounted) return;
    try {
      final info = await widget.controller.pluginInstallFromDir(path);
      if (mounted && info != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTokens.overlay,
            content: Text(
              l10n.pluginInstalled(info.name),
              style: AppTheme.ui(size: AppTokens.textMeta),
            ),
          ),
        );
      }
      await _load();
      widget.onPluginsChanged?.call();
    } catch (err) {
      if (mounted) {
        setState(() => _error = '$err');
      }
    }
  }

  Future<void> _installFromZip() async {
    final l10n = AppLocalizations.of(context)!;
    final file = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[
        XTypeGroup(label: 'ZIP', extensions: <String>['zip']),
      ],
    );
    if (file == null || file.path.trim().isEmpty || !mounted) return;
    try {
      final info = await PluginInstaller.installFromZip(
        widget.controller,
        file.path,
      );
      if (mounted && info != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTokens.overlay,
            content: Text(
              l10n.pluginInstalled(info.name),
              style: AppTheme.ui(size: AppTokens.textMeta),
            ),
          ),
        );
      }
      await _load();
      widget.onPluginsChanged?.call();
    } catch (err) {
      if (mounted) {
        setState(() => _error = '$err');
      }
    }
  }

  Future<void> _uninstallPlugin(plugin_bridge.PluginInfo plugin) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(l10n.pluginUninstall),
        content: Text(
          l10n.pluginUninstallConfirm(plugin.name),
          style: AppTheme.ui(size: AppTokens.textMeta),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: AppTheme.destructiveButtonStyle(),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.pluginUninstall),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.controller.pluginUninstall(plugin.id);
      await _load();
      widget.onPluginsChanged?.call();
    } catch (err) {
      if (mounted) {
        setState(() => _error = '$err');
      }
    }
  }

  Future<void> _setSafeMode(bool value) async {
    try {
      await widget.controller.setPluginSafeMode(value);
      await _load();
      widget.onPluginsChanged?.call();
    } catch (err) {
      if (mounted) setState(() => _error = '$err');
    }
  }

  Future<void> _setAutoUpdateCheck(bool value) async {
    await widget.controller.setPluginAutoUpdateCheck(value);
    if (value && mounted) {
      setState(() => _autoUpdateChecked = false);
      await _load(reload: true);
    }
  }

  Future<void> _updateBundledPlugin(String pluginId) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      final info = await BundledPlugins.installToVault(
        pluginId,
        widget.controller,
      );
      if (info != null && mounted) {
        await _load(reload: true);
        widget.onPluginsChanged?.call();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTokens.overlay,
            content: Text(
              l10n.pluginUpdated(info.name, info.version),
              style: AppTheme.ui(size: AppTokens.textMeta),
            ),
          ),
        );
      }
    } catch (err) {
      if (mounted) setState(() => _error = '$err');
    }
  }

  Future<void> _retryPlugin(plugin_bridge.PluginInfo plugin) async {
    try {
      if (plugin.enabled) {
        await _togglePlugin(plugin, false);
        await _togglePlugin(plugin, true);
      } else {
        await _load(reload: true);
        widget.onPluginsChanged?.call();
      }
    } catch (err) {
      if (mounted) setState(() => _error = '$err');
    }
  }

  Future<void> _showPluginDetails(
    plugin_bridge.PluginInfo plugin,
    AppLocalizations l10n,
  ) async {
    final status = plugin.error != null
        ? '${l10n.errorTitle}: ${plugin.error}'
        : plugin.loaded
        ? l10n.pluginLoaded
        : l10n.pluginNotLoaded;
    final rows = <(String, String)>[
      (l10n.pluginDetailId, plugin.id),
      (l10n.settingsVersion, plugin.version),
      (l10n.pluginDetailApiVersion, 'v${plugin.apiVersion}'),
      (l10n.pluginDetailAuthor, plugin.author.isEmpty ? '—' : plugin.author),
      (l10n.pluginDetailStatus, status),
      (
        l10n.pluginPermissions,
        plugin.permissions.isEmpty ? '—' : plugin.permissions.join(', '),
      ),
      (l10n.pluginCommands, '${plugin.commands.length}'),
      (l10n.pluginViews, '${plugin.views.length}'),
      (
        l10n.pluginDetailKeybindings,
        plugin.keybindings.isEmpty
            ? '—'
            : plugin.keybindings
                  .map((k) => '${k.commandId} (${k.shortcut})')
                  .join(', '),
      ),
      (
        l10n.pluginDetailCodeBlocks,
        plugin.codeBlocks.isEmpty ? '—' : plugin.codeBlocks.join(', '),
      ),
      (l10n.pluginDataFolder, '.locus/plugins/${plugin.id}/data.json'),
    ];
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(
          l10n.pluginDetailsTitle,
          style: AppTheme.ui(
            size: AppTokens.textSection,
            weight: FontWeight.w600,
          ),
        ),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final row in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppTokens.space2),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 110,
                          child: Text(
                            row.$1,
                            style: AppTheme.ui(
                              size: AppTokens.textMeta,
                              color: AppTokens.inkMuted,
                            ),
                          ),
                        ),
                        Expanded(
                          child: SelectableText(
                            row.$2,
                            style: AppTheme.ui(
                              size: AppTokens.textMeta,
                              tabular: true,
                            ),
                          ),
                        ),
                      ],
                    ),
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
    );
  }

  Future<void> _showPluginLogs(
    plugin_bridge.PluginInfo plugin,
    AppLocalizations l10n,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(
          '${plugin.name} · ${l10n.pluginLogs}',
          style: AppTheme.ui(
            size: AppTokens.textSection,
            weight: FontWeight.w600,
          ),
        ),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: plugin.logs.isEmpty
                ? Text(
                    l10n.pluginNoLogs,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      color: AppTokens.inkMuted,
                    ),
                  )
                : SelectableText(
                    plugin.logs.join('\n'),
                    style: AppTheme.mono(size: AppTokens.textMeta),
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
    );
  }

  Future<void> _showPluginDataFolder(
    plugin_bridge.PluginInfo plugin,
    AppLocalizations l10n,
  ) async {
    final path = '.locus/plugins/${plugin.id}/data.json';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(
          l10n.pluginDataFolder,
          style: AppTheme.ui(
            size: AppTokens.textSection,
            weight: FontWeight.w600,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.pluginDataFolderHint(plugin.id),
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                color: AppTokens.inkSecondary,
              ),
            ),
            const SizedBox(height: AppTokens.space2),
            SelectableText(
              path,
              style: AppTheme.mono(size: AppTokens.textMeta),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.close),
          ),
        ],
      ),
    );
  }

  Widget _optionPill({
    required Key key,
    required String label,
    String? tooltip,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    final content = Container(
      key: key,
      padding: const EdgeInsets.only(left: 10, right: 2),
      decoration: BoxDecoration(
        color: value ? AppTokens.activeBg : AppTokens.surface,
        border: Border.all(
          color: value ? AppTokens.accentPrimary : AppTokens.borderSubtle,
          width: 0.75,
        ),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm + 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: AppTheme.ui(
              size: AppTokens.textKicker,
              weight: FontWeight.w500,
              color: value ? AppTokens.accentPrimary : AppTokens.inkSecondary,
            ),
          ),
          Transform.scale(
            scale: 0.72,
            child: Switch(value: value, onChanged: onChanged),
          ),
        ],
      ),
    );
    return tooltip == null ? content : Tooltip(message: tooltip, child: content);
  }

  Widget _tabButton(String label, _PluginManagerTab tab, int count) {
    final active = _tab == tab;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return InkWell(
      borderRadius: BorderRadius.circular(AppTokens.radiusSm - 1),
      hoverColor: AppTokens.hoverBg,
      onTap: () => setState(() => _tab = tab),
      child: AnimatedContainer(
        duration: AppTokens.duration(
          AppTokens.motionMicro,
          reducedMotion: reducedMotion,
        ),
        curve: AppTokens.curveStandard,
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space3,
          vertical: AppTokens.space1 + 2,
        ),
        decoration: BoxDecoration(
          color: active ? AppTokens.canvas : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm - 1),
          boxShadow: active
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
            Text(
              label,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                weight: active ? FontWeight.w600 : FontWeight.w500,
                color: active ? AppTokens.inkPrimary : AppTokens.inkSecondary,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '$count',
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                weight: FontWeight.w600,
                color: active ? AppTokens.inkSecondary : AppTokens.inkMuted,
                tabular: true,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final touch = isTouchLayout(context);
    final canInstallBundled = !widget.controller.snapshot.isSample;

    final headerActions = <Widget>[
      IconButton(
        tooltip: l10n.pluginInstallFolder,
        iconSize: AppTokens.iconSm,
        padding: EdgeInsets.zero,
        constraints: BoxConstraints(
          minWidth: touch ? kMinTouchTarget : 32,
          minHeight: touch ? kMinTouchTarget : 32,
        ),
        onPressed: _installFromFolder,
        icon: Icon(LucideIcons.folderPlus, color: AppTokens.inkSecondary),
      ),
      IconButton(
        tooltip: l10n.pluginInstallZip,
        iconSize: AppTokens.iconSm,
        padding: EdgeInsets.zero,
        constraints: BoxConstraints(
          minWidth: touch ? kMinTouchTarget : 32,
          minHeight: touch ? kMinTouchTarget : 32,
        ),
        onPressed: _installFromZip,
        icon: Icon(LucideIcons.fileArchive, color: AppTokens.inkSecondary),
      ),
      IconButton(
        tooltip: l10n.pluginsReload,
        iconSize: AppTokens.iconSm,
        padding: EdgeInsets.zero,
        constraints: BoxConstraints(
          minWidth: touch ? kMinTouchTarget : 32,
          minHeight: touch ? kMinTouchTarget : 32,
        ),
        onPressed: () async {
          await _load(reload: true);
          widget.onPluginsChanged?.call();
        },
        icon: Icon(LucideIcons.refreshCw, color: AppTokens.inkSecondary),
      ),
      if (!widget.embedded)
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
    ];

    final content = Column(
      mainAxisSize: widget.embedded ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: widget.embedded
              ? null
              : (touch
                    ? AppTokens.mobileTopBarHeight
                    : AppTokens.modalHeaderHeight),
          padding: EdgeInsets.symmetric(
            horizontal: AppTokens.space5,
            vertical: widget.embedded ? AppTokens.space3 : 0,
          ),
          decoration: BoxDecoration(
            color: widget.embedded ? AppTokens.canvas : AppTokens.surface,
            border: Border(
              bottom: BorderSide(color: AppTokens.borderSubtle, width: 0.75),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.pluginsTitle,
                  style: AppTheme.ui(
                    size: widget.embedded
                        ? AppTokens.textMeta
                        : AppTokens.textSection,
                    weight: FontWeight.w600,
                    color: widget.embedded
                        ? AppTokens.inkSecondary
                        : AppTokens.inkPrimary,
                  ),
                ),
              ),
              ...headerActions,
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.space5,
            AppTokens.space3,
            AppTokens.space5,
            AppTokens.space3,
          ),
          child: Wrap(
            spacing: AppTokens.space3,
            runSpacing: AppTokens.space2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppTokens.elevated.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm + 2),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _tabButton(
                      l10n.pluginsTabInstalled,
                      _PluginManagerTab.installed,
                      _plugins.length,
                    ),
                    if (canInstallBundled)
                      _tabButton(
                        l10n.pluginsTabCatalog,
                        _PluginManagerTab.catalog,
                        BundledPlugins.catalog.length,
                      ),
                  ],
                ),
              ),
              SizedBox(
                width: 220,
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  style: AppTheme.ui(size: AppTokens.textMeta),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: l10n.pluginsSearchHint,
                    prefixIcon: const Icon(
                      LucideIcons.search,
                      size: AppTokens.iconXs,
                    ),
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                    suffixIcon: _searchQuery.isEmpty
                        ? null
                        : IconButton(
                            iconSize: AppTokens.iconXs,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 24,
                              minHeight: 24,
                            ),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                            icon: Icon(LucideIcons.x, color: AppTokens.inkMuted),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.space5,
            0,
            AppTokens.space5,
            AppTokens.space3,
          ),
          child: Wrap(
            spacing: AppTokens.space2,
            runSpacing: AppTokens.space2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _optionPill(
                key: const ValueKey<String>('plugin-safe-mode'),
                label: l10n.pluginSafeMode,
                tooltip: l10n.pluginSafeModeDesc,
                value: widget.controller.pluginSafeMode,
                onChanged: _setSafeMode,
              ),
              _optionPill(
                key: const ValueKey<String>('plugin-auto-update'),
                label: l10n.pluginAutoUpdateCheck,
                value: widget.controller.pluginAutoUpdateCheck,
                onChanged: _setAutoUpdateCheck,
              ),
              if (widget.controller.pluginSafeMode)
                Text(
                  l10n.pluginSafeModeEnabled,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    color: AppTokens.statusWarn,
                  ),
                ),
            ],
          ),
        ),
        if (_error != null)
          Container(
            margin: const EdgeInsets.fromLTRB(
              AppTokens.space5,
              0,
              AppTokens.space5,
              AppTokens.space3,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3 + 2,
              vertical: AppTokens.space2 + 2,
            ),
            decoration: BoxDecoration(
              color: AppTokens.signalRec.withValues(alpha: 0.12),
              border: Border.all(
                color: AppTokens.signalRec.withValues(alpha: 0.35),
              ),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _error!,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      color: AppTokens.signalRec,
                    ),
                  ),
                ),
                if (!widget.controller.pluginSafeMode)
                  TextButton(
                    key: const ValueKey<String>('plugin-error-safe-mode'),
                    onPressed: () => _setSafeMode(true),
                    child: Text(
                      l10n.pluginEnableSafeMode,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.signalRec,
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: l10n.close,
                  iconSize: AppTokens.iconXs,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 24,
                    minHeight: 24,
                  ),
                  onPressed: () => setState(() => _error = null),
                  icon: Icon(LucideIcons.x, color: AppTokens.signalRec),
                ),
              ],
            ),
          ),
        Divider(height: 1, color: AppTokens.borderSubtle),
        if (widget.embedded)
          Expanded(child: _buildBody(l10n))
        else
          Flexible(child: _buildBody(l10n)),
      ],
    );

    if (widget.embedded) {
      return content;
    }

    return Material(
      color: Colors.transparent,
      child: Container(
        width: (MediaQuery.sizeOf(context).width - 24).clamp(300.0, 680.0),
        constraints: const BoxConstraints(maxHeight: 660),
        decoration: BoxDecoration(
          color: AppTokens.overlay,
          border: Border.all(color: AppTokens.borderSubtle, width: 1),
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          boxShadow: AppTheme.elevatedShadow(),
        ),
        clipBehavior: Clip.antiAlias,
        child: content,
      ),
    );
  }

  Widget _buildPluginSettings(
    plugin_bridge.PluginInfo plugin,
    AppLocalizations l10n,
  ) {
    List<dynamic> fields = const <dynamic>[];
    try {
      final decoded = jsonDecode(plugin.settingsSchemaJson);
      if (decoded is Map<String, dynamic> && decoded['fields'] is List) {
        fields = decoded['fields'] as List<dynamic>;
      }
    } catch (_) {
      fields = const <dynamic>[];
    }
    if (fields.isEmpty) return const SizedBox.shrink();
    final data = _pluginData.putIfAbsent(plugin.id, () => <String, dynamic>{});
    return Padding(
      padding: const EdgeInsets.only(top: AppTokens.space3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Divider(height: 1, color: AppTokens.borderSubtle),
          const SizedBox(height: AppTokens.space2),
          Text(
            l10n.settingsTitle,
            style: AppTheme.ui(
              size: AppTokens.textKicker,
              weight: FontWeight.w600,
              color: AppTokens.inkMuted,
            ),
          ),
          for (final rawField in fields)
            if (rawField is Map<String, dynamic>)
              Padding(
                padding: const EdgeInsets.only(top: AppTokens.space1),
                child: _buildPluginSettingField(plugin.id, rawField, data),
              ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () async {
                try {
                  await widget.controller.pluginSaveData(
                    plugin.id,
                    jsonEncode(data),
                  );
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        backgroundColor: AppTokens.overlay,
                        content: Text(
                          l10n.pluginSettingsSaved,
                          style: AppTheme.ui(size: AppTokens.textMeta),
                        ),
                      ),
                    );
                  }
                  await _load();
                } catch (err) {
                  if (mounted) setState(() => _error = '$err');
                }
              },
              child: Text(
                l10n.pluginSaveSettings,
                style: AppTheme.ui(size: AppTokens.textKicker),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPluginSettingField(
    String pluginId,
    Map<String, dynamic> rawField,
    Map<String, dynamic> data,
  ) {
    final key = rawField['key']?.toString() ?? '';
    final label = rawField['label']?.toString() ?? key;
    if (rawField['type'] == 'toggle') {
      return Row(
        children: [
          Expanded(
            child: Text(label, style: AppTheme.ui(size: AppTokens.textMeta)),
          ),
          Switch(
            value: (data[key] ?? rawField['defaultValue'] ?? false) == true,
            onChanged: (value) {
              setState(() => data[key] = value);
            },
          ),
        ],
      );
    }
    if (rawField['type'] == 'select' &&
        rawField['options'] is List &&
        (rawField['options'] as List).isNotEmpty) {
      final options = (rawField['options'] as List)
          .map((o) => o.toString())
          .toSet()
          .toList();
      final candidate =
          (data[key] ?? rawField['defaultValue'] ?? options.first).toString();
      final safeValue = options.contains(candidate) ? candidate : options.first;
      return Row(
        children: [
          Expanded(
            child: Text(label, style: AppTheme.ui(size: AppTokens.textMeta)),
          ),
          const SizedBox(width: AppTokens.space2),
          Flexible(
            child: DropdownButton<String>(
              isExpanded: false,
              dropdownColor: AppTokens.overlay,
              value: safeValue,
              items: [
                for (final option in options)
                  DropdownMenuItem<String>(
                    value: option,
                    child: Text(
                      option,
                      style: AppTheme.ui(size: AppTokens.textMeta),
                    ),
                  ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() => data[key] = value);
                }
              },
            ),
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: Text(label, style: AppTheme.ui(size: AppTokens.textMeta)),
        ),
        const SizedBox(width: AppTokens.space2),
        SizedBox(
          width: 170,
          child: TextFormField(
            key: ValueKey<String>('plugin-setting-$pluginId-$key'),
            initialValue:
                (data[key] ?? rawField['defaultValue'] ?? '').toString(),
            style: AppTheme.ui(size: AppTokens.textMeta),
            onChanged: (value) => data[key] = value,
          ),
        ),
      ],
    );
  }

  Widget _buildBody(AppLocalizations l10n) {
    if (_loading && _plugins.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(AppTokens.space4),
        child: Center(
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    final q = _searchQuery.trim().toLowerCase();
    final installedIds = _plugins.map((p) => p.id).toSet();

    if (_tab == _PluginManagerTab.catalog &&
        !widget.controller.snapshot.isSample) {
      final catalogItems = BundledPlugins.catalog.where((item) {
        if (q.isEmpty) return true;
        return item.name.toLowerCase().contains(q) ||
            item.description.toLowerCase().contains(q) ||
            item.category.toLowerCase().contains(q) ||
            item.id.toLowerCase().contains(q);
      }).toList();

      return ListView(
        shrinkWrap: !widget.embedded,
        padding: const EdgeInsets.all(AppTokens.space4),
        children: [
          for (final item in catalogItems)
            Padding(
              padding: const EdgeInsets.only(bottom: AppTokens.space2 + 2),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space4,
                  vertical: AppTokens.space3,
                ),
                decoration: BoxDecoration(
                  color: AppTokens.surface,
                  border: Border.all(color: AppTokens.borderSubtle),
                  borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  item.name,
                                  style: AppTheme.ui(
                                    size: AppTokens.textBody,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppTokens.space2),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTokens.elevated.withValues(
                                    alpha: 0.85,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    AppTokens.radiusFull,
                                  ),
                                ),
                                child: Text(
                                  item.category,
                                  style: AppTheme.ui(
                                    size: AppTokens.textKicker,
                                    weight: FontWeight.w500,
                                    color: AppTokens.inkMuted,
                                    tabular: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppTokens.space1 + 2),
                              Text(
                                'v${item.version}',
                                style: AppTheme.ui(
                                  size: AppTokens.textKicker,
                                  color: AppTokens.inkMuted,
                                  tabular: true,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            item.description,
                            style: AppTheme.ui(
                              size: AppTokens.textMeta,
                              color: AppTokens.inkSecondary,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppTokens.space3),
                    if (installedIds.contains(item.id))
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (BundledPlugins.hasUpdate(
                            item.id,
                            _plugins
                                .firstWhere((p) => p.id == item.id)
                                .version,
                          )) ...[
                            OutlinedButton(
                              key: ValueKey<String>('catalog-update-${item.id}'),
                              onPressed: () => _updateBundledPlugin(item.id),
                              child: Text(l10n.pluginUpdate),
                            ),
                            const SizedBox(width: AppTokens.space2),
                          ] else ...[
                            Icon(
                              LucideIcons.check,
                              size: AppTokens.iconSm,
                              color: AppTokens.statusOk,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              l10n.pluginCatalogInstalled,
                              style: AppTheme.ui(
                                size: AppTokens.textKicker,
                                color: AppTokens.inkSecondary,
                              ),
                            ),
                          ],
                        ],
                      )
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppTokens.elevated.withValues(alpha: 0.85),
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusFull,
                              ),
                            ),
                            child: Text(
                              l10n.pluginNotInstalled,
                              style: AppTheme.ui(
                                size: AppTokens.textKicker,
                                color: AppTokens.inkMuted,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppTokens.space1),
                          OutlinedButton(
                            onPressed: () async {
                              try {
                                final info = await BundledPlugins.installToVault(
                                  item.id,
                                  widget.controller,
                                );
                                if (info != null && mounted) {
                                  await _load(reload: true);
                                  widget.onPluginsChanged?.call();
                                }
                              } catch (err) {
                                if (mounted) {
                                  setState(() => _error = err.toString());
                                }
                              }
                            },
                            child: Text(l10n.pluginInstall),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
        ],
      );
    }

    final filteredPlugins = _plugins.where((plugin) {
      if (q.isEmpty) return true;
      return plugin.name.toLowerCase().contains(q) ||
          plugin.description.toLowerCase().contains(q) ||
          plugin.author.toLowerCase().contains(q) ||
          plugin.id.toLowerCase().contains(q);
    }).toList();

    return ListView(
      shrinkWrap: !widget.embedded,
      padding: const EdgeInsets.all(AppTokens.space4),
      children: [
        if (filteredPlugins.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: AppTokens.space3),
            child: Text(
              l10n.pluginNoPlugins,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                color: AppTokens.inkMuted,
              ),
            ),
          ),
        for (final plugin in filteredPlugins)
          Padding(
            key: _pluginKeys.putIfAbsent(plugin.id, () => GlobalKey()),
            padding: const EdgeInsets.only(bottom: AppTokens.space2 + 2),
            child: _buildPluginCard(plugin, l10n),
          ),
      ],
    );
  }

  Widget _buildPluginCard(
    plugin_bridge.PluginInfo plugin,
    AppLocalizations l10n,
  ) {
    final hasSettings = plugin.settingsSchemaJson.trim().isNotEmpty;
    final settingsExpanded = _expandedSettings.contains(plugin.id);
    final touch = isTouchLayout(context);
    final catalogMeta = BundledPlugins.catalogEntry(plugin.id);
    final hasUpdate =
        catalogMeta != null &&
        BundledPlugins.hasUpdate(plugin.id, plugin.version);
    final safeMode = widget.controller.pluginSafeMode;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.space4,
        vertical: AppTokens.space3,
      ),
      decoration: BoxDecoration(
        border: Border.all(color: AppTokens.borderSubtle),
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        color: AppTokens.surface,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            plugin.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.ui(
                              size: AppTokens.textBody,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppTokens.space2),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppTokens.elevated.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusFull,
                            ),
                          ),
                          child: Text(
                            'v${plugin.version}',
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              weight: FontWeight.w500,
                              color: AppTokens.inkMuted,
                              tabular: true,
                            ),
                          ),
                        ),
                        if (plugin.error != null) ...[
                          const SizedBox(width: AppTokens.space1),
                          _PluginStatusBadge(
                            label: l10n.errorTitle,
                            color: AppTokens.signalRec,
                          ),
                        ] else if (BundledPlugins.catalogEntry(plugin.id)
                                ?.experimental ==
                            true) ...[
                          const SizedBox(width: AppTokens.space1),
                          _PluginStatusBadge(
                            label: l10n.pluginExperimental,
                            color: AppTokens.statusWarn,
                          ),
                        ],
                      ],
                    ),
                    if (plugin.author.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          plugin.author,
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            color: AppTokens.inkMuted,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (hasSettings)
                IconButton(
                  tooltip: l10n.pluginSettingsToggle,
                  iconSize: AppTokens.iconSm,
                  padding: EdgeInsets.zero,
                  constraints: BoxConstraints(
                    minWidth: touch ? kMinTouchTarget : 32,
                    minHeight: touch ? kMinTouchTarget : 32,
                  ),
                  onPressed: () {
                    setState(() {
                      if (settingsExpanded) {
                        _expandedSettings.remove(plugin.id);
                      } else {
                        _expandedSettings.add(plugin.id);
                      }
                    });
                  },
                  icon: Icon(
                    LucideIcons.settings,
                    color: settingsExpanded
                        ? AppTokens.accentPrimary
                        : AppTokens.inkSecondary,
                  ),
                ),
              Switch(
                value: plugin.enabled,
                onChanged: safeMode
                    ? null
                    : (value) => _togglePlugin(plugin, value),
              ),
              PopupMenuButton<String>(
                key: ValueKey<String>('plugin-menu-${plugin.id}'),
                tooltip: l10n.pluginMoreActions,
                color: AppTokens.overlay,
                padding: EdgeInsets.zero,
                iconSize: AppTokens.iconSm,
                constraints: BoxConstraints(
                  minWidth: touch ? kMinTouchTarget : 32,
                  minHeight: touch ? kMinTouchTarget : 32,
                ),
                icon: Icon(
                  LucideIcons.moreVertical,
                  color: AppTokens.inkSecondary,
                ),
                onSelected: (action) async {
                  switch (action) {
                    case 'details':
                      await _showPluginDetails(plugin, l10n);
                    case 'data':
                      await _showPluginDataFolder(plugin, l10n);
                    case 'logs':
                      await _showPluginLogs(plugin, l10n);
                    case 'retry':
                      await _retryPlugin(plugin);
                    case 'uninstall':
                      await _uninstallPlugin(plugin);
                  }
                },
                itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
                  PopupMenuItem<String>(
                    value: 'details',
                    child: Text(l10n.pluginDetails),
                  ),
                  PopupMenuItem<String>(
                    value: 'data',
                    child: Text(l10n.pluginDataFolder),
                  ),
                  PopupMenuItem<String>(
                    value: 'logs',
                    child: Text(l10n.pluginViewLogs),
                  ),
                  if (plugin.error != null || !plugin.loaded)
                    PopupMenuItem<String>(
                      value: 'retry',
                      child: Text(l10n.pluginRetry),
                    ),
                  const PopupMenuDivider(),
                  PopupMenuItem<String>(
                    value: 'uninstall',
                    child: Text(l10n.pluginUninstall),
                  ),
                ],
              ),
            ],
          ),
          if (plugin.description.isNotEmpty) ...[
            const SizedBox(height: AppTokens.space1),
            Text(
              plugin.description,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                color: AppTokens.inkSecondary,
                height: 1.4,
              ),
            ),
          ],
          if (hasUpdate) ...[
            const SizedBox(height: AppTokens.space2),
            Row(
              children: [
                Icon(
                  LucideIcons.arrowUpCircle,
                  size: AppTokens.iconXs,
                  color: AppTokens.statusWarn,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${l10n.pluginUpdateAvailable} · v${catalogMeta.version}',
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.statusWarn,
                      tabular: true,
                    ),
                  ),
                ),
                OutlinedButton(
                  key: ValueKey<String>('plugin-update-${plugin.id}'),
                  onPressed: () => _updateBundledPlugin(plugin.id),
                  child: Text(l10n.pluginUpdate),
                ),
              ],
            ),
          ],
          if (plugin.permissions.isNotEmpty) ...[
            const SizedBox(height: AppTokens.space2),
            Wrap(
              spacing: AppTokens.space1 + 2,
              runSpacing: AppTokens.space1 + 2,
              children: [
                for (final permission in plugin.permissions)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: plugin.approvedPermissions.contains(permission)
                          ? AppTokens.activeBg
                          : AppTokens.elevated.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(
                        AppTokens.radiusFull,
                      ),
                    ),
                    child: Text(
                      permission,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        weight: FontWeight.w500,
                        color: plugin.approvedPermissions.contains(permission)
                            ? AppTokens.accentPrimary
                            : AppTokens.inkMuted,
                        tabular: true,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (plugin.statusText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppTokens.space2),
              child: Text(
                plugin.statusText,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkSecondary,
                  tabular: true,
                ),
              ),
            ),
          if (hasSettings && settingsExpanded)
            _buildPluginSettings(plugin, l10n),
          if (plugin.error != null) ...[
            const SizedBox(height: AppTokens.space2),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space3,
                vertical: AppTokens.space2,
              ),
              decoration: BoxDecoration(
                color: AppTokens.signalRec.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                border: Border.all(
                  color: AppTokens.signalRec.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${l10n.errorTitle}: ${plugin.error}',
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        color: AppTokens.signalRec,
                      ),
                    ),
                  ),
                  TextButton(
                    key: ValueKey<String>('plugin-retry-${plugin.id}'),
                    onPressed: () => _retryPlugin(plugin),
                    child: Text(
                      l10n.pluginRetry,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.signalRec,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (plugin.commands.isNotEmpty) ...[
            const SizedBox(height: AppTokens.space2),
            Text(
              l10n.pluginCommands,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                weight: FontWeight.w600,
                color: AppTokens.inkMuted,
              ),
            ),
            for (final command in plugin.commands)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      command.title,
                      style: AppTheme.ui(size: AppTokens.textMeta),
                    ),
                  ),
                  TextButton(
                    onPressed: plugin.loaded
                        ? () => _runCommand(plugin, command.id)
                        : null,
                    child: Text(
                      l10n.pluginRunCommand,
                      style: AppTheme.ui(size: AppTokens.textKicker),
                    ),
                  ),
                ],
              ),
          ],
          if (plugin.views.isNotEmpty) ...[
            const SizedBox(height: AppTokens.space2),
            Text(
              l10n.pluginViews,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                weight: FontWeight.w600,
                color: AppTokens.inkMuted,
              ),
            ),
            for (final view in plugin.views) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      view.title,
                      style: AppTheme.ui(size: AppTokens.textMeta),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      final key = '${plugin.id}:${view.id}';
                      setState(() {
                        _openViewKey = _openViewKey == key ? null : key;
                      });
                    },
                    child: Text(
                      l10n.pluginOpenView,
                      style: AppTheme.ui(size: AppTokens.textKicker),
                    ),
                  ),
                ],
              ),
              if (_openViewKey == '${plugin.id}:${view.id}')
                PluginViewPanel(
                  pluginId: plugin.id,
                  viewId: view.id,
                  schemaJson: view.schemaJson,
                  onEvent: (event) async {
                    await widget.controller.pluginUiEvent(
                      plugin.id,
                      view.id,
                      jsonEncode(event),
                    );
                    await _load();
                  },
                ),
            ],
          ],
          if (plugin.logs.isNotEmpty) ...[
            const SizedBox(height: AppTokens.space2),
            Text(
              l10n.pluginLogs,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                weight: FontWeight.w600,
                color: AppTokens.inkMuted,
              ),
            ),
            for (final line in plugin.logs.reversed.take(3))
              Text(
                line,
                style: AppTheme.mono(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                ),
              ),
          ],
        ],
      ),
    );
  }
}


class _PluginStatusBadge extends StatelessWidget {
  const _PluginStatusBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 0.75),
        borderRadius: BorderRadius.circular(AppTokens.radiusFull),
      ),
      child: Text(
        label,
        style: AppTheme.ui(
          size: AppTokens.textKicker,
          weight: FontWeight.w500,
          color: color,
          tabular: true,
        ),
      ),
    );
  }
}
