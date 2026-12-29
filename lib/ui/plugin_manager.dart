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
          padding: const EdgeInsets.all(AppTokens.space2),
          decoration: BoxDecoration(
            color: AppTokens.codeBg,
            borderRadius: BorderRadius.circular(AppTokens.radiusXs),
            border: Border.all(color: AppTokens.border),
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

enum _PluginManagerTab { installed, catalog }

/// Plugin manager overlay: discovery, permission approval, commands, views,
/// settings schema and logs. Supports standalone modal or embedded tab mode.
class PluginManagerOverlay extends StatefulWidget {
  const PluginManagerOverlay({
    required this.controller,
    required this.onClose,
    this.onPluginsChanged,
    this.embedded = false,
    super.key,
  });

  final WorkspaceController controller;
  final VoidCallback onClose;
  final VoidCallback? onPluginsChanged;
  final bool embedded;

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
  final Map<String, Map<String, dynamic>> _pluginData =
      <String, Map<String, dynamic>>{};

  @override
  void initState() {
    super.initState();
    _load();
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
                        padding: const EdgeInsets.only(bottom: 3),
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
              style: AppTheme.mono(size: AppTokens.textKicker),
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

  Widget _tabButton(String label, _PluginManagerTab tab, int count) {
    final active = _tab == tab;
    return InkWell(
      borderRadius: BorderRadius.circular(AppTokens.radiusXs),
      onTap: () => setState(() => _tab = tab),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space2 + 2,
          vertical: AppTokens.space1 + 2,
        ),
        decoration: BoxDecoration(
          color: active ? AppTokens.elevated : Colors.transparent,
          border: Border.all(
            color: active ? AppTokens.borderStrong : AppTokens.border,
          ),
          borderRadius: BorderRadius.circular(AppTokens.radiusXs),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                weight: active ? FontWeight.w600 : FontWeight.w400,
                color: active ? AppTokens.inkPrimary : AppTokens.inkSecondary,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '$count',
              style: AppTheme.mono(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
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
        iconSize: 16,
        padding: EdgeInsets.zero,
        constraints: BoxConstraints(
          minWidth: touch ? kMinTouchTarget : 34,
          minHeight: touch ? kMinTouchTarget : 34,
        ),
        onPressed: _installFromFolder,
        icon: Icon(LucideIcons.folderPlus, color: AppTokens.inkMuted),
      ),
      IconButton(
        tooltip: l10n.pluginInstallZip,
        iconSize: 16,
        padding: EdgeInsets.zero,
        constraints: BoxConstraints(
          minWidth: touch ? kMinTouchTarget : 34,
          minHeight: touch ? kMinTouchTarget : 34,
        ),
        onPressed: _installFromZip,
        icon: Icon(LucideIcons.fileArchive, color: AppTokens.inkMuted),
      ),
      IconButton(
        tooltip: l10n.pluginsReload,
        iconSize: 16,
        padding: EdgeInsets.zero,
        constraints: BoxConstraints(
          minWidth: touch ? kMinTouchTarget : 34,
          minHeight: touch ? kMinTouchTarget : 34,
        ),
        onPressed: () async {
          await _load(reload: true);
          widget.onPluginsChanged?.call();
        },
        icon: Icon(LucideIcons.refreshCw, color: AppTokens.inkMuted),
      ),
      if (!widget.embedded)
        IconButton(
          tooltip: l10n.close,
          iconSize: 16,
          padding: EdgeInsets.zero,
          constraints: BoxConstraints(
            minWidth: touch ? kMinTouchTarget : 34,
            minHeight: touch ? kMinTouchTarget : 34,
          ),
          onPressed: widget.onClose,
          icon: Icon(LucideIcons.x, color: AppTokens.inkMuted),
        ),
    ];

    final content = Column(
      mainAxisSize: widget.embedded ? MainAxisSize.max : MainAxisSize.min,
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
              ...headerActions,
            ],
          ),
        ),
        Divider(height: 1, color: AppTokens.border),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.space3,
            AppTokens.space2,
            AppTokens.space3,
            AppTokens.space2,
          ),
          child: Wrap(
            spacing: AppTokens.space2,
            runSpacing: AppTokens.space2,
            crossAxisAlignment: WrapCrossAlignment.center,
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
              SizedBox(
                width: 210,
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  style: AppTheme.ui(size: AppTokens.textMeta),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: l10n.pluginsSearchHint,
                    prefixIcon: const Icon(LucideIcons.search, size: 13),
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                    suffixIcon: _searchQuery.isEmpty
                        ? null
                        : IconButton(
                            iconSize: 12,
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
        if (_error != null)
          Container(
            margin: const EdgeInsets.fromLTRB(
              AppTokens.space3,
              0,
              AppTokens.space3,
              AppTokens.space2,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: AppTokens.space2,
            ),
            decoration: BoxDecoration(
              color: AppTokens.canvas,
              border: Border.all(color: AppTokens.signalRec),
              borderRadius: BorderRadius.circular(AppTokens.radiusXs),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _error!,
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.signalRec,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l10n.close,
                  iconSize: 14,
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
        Divider(height: 1, color: AppTokens.border),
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
          border: Border.all(color: AppTokens.borderStrong, width: 1),
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        ),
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
      padding: const EdgeInsets.only(top: AppTokens.space2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Divider(height: 1, color: AppTokens.border),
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
        padding: const EdgeInsets.all(AppTokens.space3),
        children: [
          for (final item in catalogItems)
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
      padding: const EdgeInsets.all(AppTokens.space3),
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
            padding: const EdgeInsets.only(bottom: AppTokens.space2),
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
                        const SizedBox(width: 6),
                        Text(
                          'v${plugin.version}',
                          style: AppTheme.mono(
                            size: AppTokens.textKicker,
                            color: AppTokens.inkMuted,
                          ),
                        ),
                      ],
                    ),
                    if (plugin.author.isNotEmpty)
                      Text(
                        plugin.author,
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                  ],
                ),
              ),
              if (hasSettings)
                IconButton(
                  tooltip: l10n.pluginSettingsToggle,
                  iconSize: 15,
                  padding: EdgeInsets.zero,
                  constraints: BoxConstraints(
                    minWidth: touch ? kMinTouchTarget : 34,
                    minHeight: touch ? kMinTouchTarget : 34,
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
                        : AppTokens.inkMuted,
                  ),
                ),
              Switch(
                value: plugin.enabled,
                onChanged: (value) => _togglePlugin(plugin, value),
              ),
              IconButton(
                tooltip: l10n.pluginUninstall,
                iconSize: 15,
                padding: EdgeInsets.zero,
                constraints: BoxConstraints(
                  minWidth: touch ? kMinTouchTarget : 34,
                  minHeight: touch ? kMinTouchTarget : 34,
                ),
                onPressed: () => _uninstallPlugin(plugin),
                icon: Icon(LucideIcons.trash2, color: AppTokens.inkMuted),
              ),
            ],
          ),
          if (plugin.description.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              plugin.description,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                color: AppTokens.inkSecondary,
              ),
            ),
          ],
          if (plugin.permissions.isNotEmpty) ...[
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
          ],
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
          if (hasSettings && settingsExpanded)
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
