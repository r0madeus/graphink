import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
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
          padding: const EdgeInsets.all(AppTokens.space2),
          color: AppTokens.canvas,
          child: Text(
            node['text']?.toString() ?? '',
            style: AppTheme.mono(size: AppTokens.textMeta),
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
            .toList();
        final current =
            (_values[id] ??
                    node['value'] ??
                    (options.isNotEmpty ? options.first : ''))
                .toString();
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (node['label'] != null)
              Padding(
                padding: const EdgeInsets.only(right: AppTokens.space2),
                child: Text(
                  node['label'].toString(),
                  style: AppTheme.ui(size: AppTokens.textMeta),
                ),
              ),
            DropdownButton<String>(
              value: options.contains(current) ? current : null,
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
        return Row(
          mainAxisSize: MainAxisSize.min,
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
      padding: const EdgeInsets.all(AppTokens.space3),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        border: Border.all(color: AppTokens.border),
        borderRadius: BorderRadius.circular(AppTokens.radiusXs),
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

/// Plugin manager overlay: discovery, permission approval, commands, views,
/// settings schema and logs.
class PluginManagerOverlay extends StatefulWidget {
  const PluginManagerOverlay({
    required this.controller,
    required this.onClose,
    this.onPluginsChanged,
    super.key,
  });

  final WorkspaceController controller;
  final VoidCallback onClose;
  final VoidCallback? onPluginsChanged;

  @override
  State<PluginManagerOverlay> createState() => _PluginManagerOverlayState();
}

class _PluginManagerOverlayState extends State<PluginManagerOverlay> {
  List<plugin_bridge.PluginInfo> _plugins = const <plugin_bridge.PluginInfo>[];
  bool _loading = true;
  String? _error;
  String? _openViewKey;
  final Map<String, Map<String, dynamic>> _pluginData =
      <String, Map<String, dynamic>>{};

  @override
  void initState() {
    super.initState();
    _load();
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
      permissions = await showDialog<List<String>>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: AppTokens.overlay,
          title: Text(l10n.pluginApproveTitle),
          content: Column(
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
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    '• $permission',
                    style: AppTheme.mono(
                      size: AppTokens.textMeta,
                      color: AppTokens.inkSecondary,
                    ),
                  ),
                ),
            ],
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
    try {
      await widget.controller.setPluginEnabled(
        plugin.id,
        enabled,
        permissions: permissions,
      );
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTokens.overlay,
            content: Text('$err', style: AppTheme.ui(size: AppTokens.textMeta)),
          ),
        );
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
              style: AppTheme.mono(size: AppTokens.textKicker),
            ),
          ),
        );
      }
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTokens.overlay,
            content: Text(
              '${l10n.errorTitle}: $err',
              style: AppTheme.ui(size: AppTokens.textMeta),
            ),
          ),
        );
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTokens.overlay,
            content: Text('$err', style: AppTheme.ui(size: AppTokens.textMeta)),
          ),
        );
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTokens.overlay,
            content: Text('$err', style: AppTheme.ui(size: AppTokens.textMeta)),
          ),
        );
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTokens.overlay,
            content: Text('$err', style: AppTheme.ui(size: AppTokens.textMeta)),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Material(
      color: Colors.transparent,
      child: Container(
        width: (MediaQuery.sizeOf(context).width - 24).clamp(300.0, 640.0),
        constraints: const BoxConstraints(maxHeight: 640),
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
                AppTokens.space1,
                AppTokens.space2,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.pluginsTitle,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.pluginInstallFolder,
                    iconSize: 17,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    onPressed: _installFromFolder,
                    icon: Icon(
                      LucideIcons.folderPlus,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.pluginInstallZip,
                    iconSize: 17,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    onPressed: _installFromZip,
                    icon: Icon(
                      LucideIcons.fileArchive,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.pluginsReload,
                    iconSize: 17,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    onPressed: () async {
                      await _load(reload: true);
                      widget.onPluginsChanged?.call();
                    },
                    icon: Icon(
                      LucideIcons.refreshCw,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.close,
                    iconSize: 17,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    onPressed: widget.onClose,
                    icon: Icon(LucideIcons.x, color: AppTokens.inkMuted),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: AppTokens.border),
            Flexible(child: _buildBody(l10n)),
          ],
        ),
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
      padding: const EdgeInsets.only(top: AppTokens.space2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.settingsTitle,
            style: AppTheme.ui(
              size: AppTokens.textKicker,
              color: AppTokens.inkMuted,
            ),
          ),
          for (final rawField in fields)
            if (rawField is Map<String, dynamic>)
              Padding(
                padding: const EdgeInsets.only(top: AppTokens.space1),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        rawField['label']?.toString() ??
                            rawField['key'].toString(),
                        style: AppTheme.ui(size: AppTokens.textMeta),
                      ),
                    ),
                    const SizedBox(width: AppTokens.space2),
                    if (rawField['type'] == 'toggle')
                      Switch(
                        value:
                            (data[rawField['key']] ??
                                rawField['defaultValue'] ??
                                false) ==
                            true,
                        onChanged: (value) {
                          setState(
                            () => data[rawField['key']!.toString()] = value,
                          );
                        },
                      )
                    else if (rawField['type'] == 'select' &&
                        rawField['options'] is List &&
                        (rawField['options'] as List).isNotEmpty)
                      DropdownButton<String>(
                        value:
                            (data[rawField['key']] ??
                                    rawField['defaultValue'] ??
                                    (rawField['options'] as List).first)
                                .toString(),
                        items: [
                          for (final option in rawField['options'] as List)
                            DropdownMenuItem<String>(
                              value: option.toString(),
                              child: Text(
                                option.toString(),
                                style: AppTheme.ui(size: AppTokens.textMeta),
                              ),
                            ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setState(
                              () => data[rawField['key']!.toString()] = value,
                            );
                          }
                        },
                      )
                    else
                      SizedBox(
                        width: 180,
                        child: TextFormField(
                          key: ValueKey<String>(
                            'plugin-setting-${plugin.id}-${rawField['key']}',
                          ),
                          initialValue:
                              (data[rawField['key']] ??
                                      rawField['defaultValue'] ??
                                      '')
                                  .toString(),
                          style: AppTheme.ui(size: AppTokens.textMeta),
                          onChanged: (value) {
                            data[rawField['key']!.toString()] = value;
                          },
                        ),
                      ),
                  ],
                ),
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
                } catch (_) {}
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
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(AppTokens.space4),
        child: Text(
          _error!,
          style: AppTheme.ui(
            size: AppTokens.textMeta,
            color: AppTokens.signalRec,
          ),
        ),
      );
    }
    final installedIds = _plugins.map((p) => p.id).toSet();
    final canInstallBundled = !widget.controller.snapshot.isSample;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(AppTokens.space3),
      children: [
        if (_plugins.isEmpty)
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
        for (final plugin in _plugins)
          Padding(
            padding: const EdgeInsets.only(bottom: AppTokens.space3),
            child: _buildPluginCard(plugin, l10n),
          ),
        if (canInstallBundled) ...[
          const SizedBox(height: AppTokens.space2),
          Divider(height: 1, color: AppTokens.border),
          const SizedBox(height: AppTokens.space3),
          Text(
            l10n.pluginBundledCatalogTitle,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              weight: FontWeight.w600,
              color: AppTokens.inkSecondary,
            ),
          ),
          const SizedBox(height: AppTokens.space2),
          for (final item in BundledPlugins.catalog)
            Padding(
              padding: const EdgeInsets.only(bottom: AppTokens.space2),
              child: Container(
                padding: const EdgeInsets.all(AppTokens.space2 + 2),
                decoration: BoxDecoration(
                  color: AppTokens.surface,
                  border: Border.all(color: AppTokens.border),
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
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
                                    size: AppTokens.textMeta,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                item.category,
                                style: AppTheme.mono(
                                  size: AppTokens.textKicker,
                                  color: AppTokens.inkMuted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.description,
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkSecondary,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppTokens.space2),
                    if (installedIds.contains(item.id))
                      Icon(
                        LucideIcons.check,
                        size: 15,
                        color: AppTokens.statusOk,
                      )
                    else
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
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildPluginCard(
    plugin_bridge.PluginInfo plugin,
    AppLocalizations l10n,
  ) {
    return Container(
      padding: const EdgeInsets.all(AppTokens.space3),
      decoration: BoxDecoration(
        border: Border.all(color: AppTokens.border),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        color: AppTokens.surface,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  plugin.name,
                  style: AppTheme.ui(
                    size: AppTokens.textBody,
                    weight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                'v${plugin.version}',
                style: AppTheme.mono(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(width: AppTokens.space2),
              Switch(
                value: plugin.enabled,
                onChanged: (value) => _togglePlugin(plugin, value),
              ),
              IconButton(
                tooltip: l10n.pluginUninstall,
                iconSize: 15,
                padding: EdgeInsets.zero,
                    constraints: BoxConstraints(
                      minWidth: isTouchLayout(context) ? 44 : 34,
                      minHeight: isTouchLayout(context) ? 44 : 34,
                    ),
                onPressed: () => _uninstallPlugin(plugin),
                icon: Icon(
                  LucideIcons.trash2,
                  color: AppTokens.inkMuted,
                ),
              ),
            ],
          ),
          if (plugin.description.isNotEmpty)
            Text(
              plugin.description,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                color: AppTokens.inkSecondary,
              ),
            ),
          if (plugin.author.isNotEmpty)
            Text(
              plugin.author,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
              ),
            ),
          const SizedBox(height: AppTokens.space1),
          Wrap(
            spacing: AppTokens.space1,
            runSpacing: AppTokens.space1,
            children: [
              for (final permission in plugin.permissions)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: AppTokens.borderStrong),
                    borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                  ),
                  child: Text(
                    permission,
                    style: AppTheme.mono(
                      size: AppTokens.textKicker,
                      color: plugin.approvedPermissions.contains(permission)
                          ? AppTokens.inkPrimary
                          : AppTokens.inkMuted,
                    ),
                  ),
                ),
            ],
          ),
          if (plugin.statusText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppTokens.space1),
              child: Text(
                plugin.statusText,
                style: AppTheme.mono(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkSecondary,
                ),
              ),
            ),
          if (plugin.settingsSchemaJson.trim().isNotEmpty)
            _buildPluginSettings(plugin, l10n),
          if (plugin.error != null) ...[
            const SizedBox(height: AppTokens.space2),
            Text(
              '${l10n.errorTitle}: ${plugin.error}',
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                color: AppTokens.signalRec,
              ),
            ),
          ],
          if (plugin.commands.isNotEmpty) ...[
            const SizedBox(height: AppTokens.space2),
            Text(
              l10n.pluginCommands,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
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
