import 'dart:async';
import 'dart:convert';
import 'dart:io' show File, Platform;

import 'package:flutter/foundation.dart';

import 'bridge/generated/api/mcp_api.dart' as mcp_bridge;
import 'locus_core.dart';

/// The local MCP bridge is a desktop feature only (Linux and Windows). Android
/// has no stdio shim or external local socket client, so it stays fully
/// disabled and its settings section is hidden.
bool get isMcpSupportedPlatform =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.windows);

bool _isSafeFlatpakId(String value) =>
    value.isNotEmpty &&
    value.length <= 128 &&
    RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(value) &&
    !value.contains('..');

String _quoteShellArg(String value) {
  if (RegExp(r'^[A-Za-z0-9_./:@%+=-]+$').hasMatch(value)) return value;
  return "'${value.replaceAll("'", "'\\''")}'";
}

/// Command line shown in Settings when Locus runs as a Flatpak. The shim runs
/// inside the same app sandbox via `flatpak run --command=...` and shares the
/// per-app runtime directory with the running instance.
String buildFlatpakMcpShimCommand({
  required String appId,
  required String vaultPath,
}) {
  final trimmed = appId.trim();
  final safeId = _isSafeFlatpakId(trimmed) ? trimmed : 'io.github.r0madeus.Locus';
  return 'flatpak run --command=locus-mcp $safeId --vault '
      '${_quoteShellArg(vaultPath)}';
}

/// Returns the Flatpak application id when running inside a Flatpak sandbox.
/// `FLATPAK_ID` is the primary signal; `/.flatpak-info` is the fallback.
String? currentFlatpakAppId() {
  if (kIsWeb) return null;
  final envId = Platform.environment['FLATPAK_ID']?.trim();
  if (envId != null && _isSafeFlatpakId(envId)) return envId;
  try {
    final info = File('/.flatpak-info');
    if (!info.existsSync()) return null;
    var inApplication = false;
    for (final line in info.readAsLinesSync()) {
      final trimmed = line.trim();
      if (trimmed.startsWith('[')) {
        inApplication = trimmed == '[Application]';
        continue;
      }
      if (inApplication && trimmed.startsWith('name=')) {
        final id = trimmed.substring(5).trim();
        return _isSafeFlatpakId(id) ? id : null;
      }
    }
  } catch (_) {
    // Not a readable Flatpak metadata file.
  }
  return null;
}

class McpAttention {
  const McpAttention({
    this.enabled = false,
    this.running = false,
    this.pendingConnections = 0,
    this.pendingProposals = 0,
  });

  final bool enabled;
  final bool running;
  final int pendingConnections;
  final int pendingProposals;

  bool get hasAttention => pendingConnections > 0 || pendingProposals > 0;

  @override
  bool operator ==(Object other) {
    return other is McpAttention &&
        other.enabled == enabled &&
        other.running == running &&
        other.pendingConnections == pendingConnections &&
        other.pendingProposals == pendingProposals;
  }

  @override
  int get hashCode =>
      Object.hash(enabled, running, pendingConnections, pendingProposals);
}

typedef McpOpenNoteHandler = Future<void> Function(String path);
typedef McpInsertTextHandler = Future<String?> Function(String text);
typedef McpRunCommandHandler = Future<void> Function(String commandId);

/// Keeps the native MCP bridge in sync with the workspace: polls UI actions
/// requested by AI clients, pushes the active note/selection/command context,
/// and exposes attention counts (pending connections and proposals).
class McpService {
  McpService._();

  static final McpService instance = McpService._();

  String? _vaultId;
  Timer? _pollTimer;
  Timer? _contextTimer;
  bool _busy = false;
  bool _enabled = false;
  int _pollTick = 0;
  String? _activePath;
  String? _activeTitle;
  int? _selectionStart;
  int? _selectionEnd;
  String? _selectionText;
  String _commandsJson = '[]';

  final ValueNotifier<McpAttention> attention = ValueNotifier(
    const McpAttention(),
  );

  McpOpenNoteHandler? openNoteHandler;
  McpInsertTextHandler? insertTextHandler;
  McpRunCommandHandler? runCommandHandler;

  String? get vaultId => _vaultId;
  bool get enabled => _enabled;

  Future<void> attach(String vaultId) async {
    if (!isMcpSupportedPlatform) {
      await detach();
      return;
    }
    if (_vaultId == vaultId) {
      await refreshStatus();
      return;
    }
    await detach();
    _vaultId = vaultId;
    try {
      final core = await LocusCore.ensureInitialized();
      var status = await core.mcpStatus(vaultId);
      if (status.enabled && !status.running) {
        status = await core.mcpEnsureServer(vaultId);
      }
      _applyStatus(status);
    } catch (_) {
      // MCP is best-effort; workspace must still open if the bridge fails.
    }
  }

  Future<void> detach() async {
    _pollTimer?.cancel();
    _pollTimer = null;
    _contextTimer?.cancel();
    _contextTimer = null;
    _vaultId = null;
    _enabled = false;
    attention.value = const McpAttention();
  }

  Future<mcp_bridge.McpStatusInfo?> refreshStatus() async {
    final vaultId = _vaultId;
    if (vaultId == null) return null;
    try {
      final core = await LocusCore.ensureInitialized();
      final status = await core.mcpStatus(vaultId);
      _applyStatus(status);
      return status;
    } catch (_) {
      return null;
    }
  }

  Future<mcp_bridge.McpStatusInfo?> setEnabled(bool enabled) async {
    final vaultId = _vaultId;
    if (vaultId == null) return null;
    final core = await LocusCore.ensureInitialized();
    final status = await core.mcpSetEnabled(vaultId, enabled: enabled);
    _applyStatus(status);
    return status;
  }

  void _applyStatus(mcp_bridge.McpStatusInfo status) {
    _enabled = status.enabled && status.running;
    attention.value = McpAttention(
      enabled: status.enabled,
      running: status.running,
      pendingConnections: status.pendingConnections,
      pendingProposals: status.pendingProposals,
    );
    if (_enabled) {
      _startPolling();
      scheduleContextPush(immediate: true);
    } else {
      _pollTimer?.cancel();
      _pollTimer = null;
    }
  }

  void _startPolling() {
    if (_pollTimer != null) return;
    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 450),
      (_) => unawaited(_pollOnce()),
    );
  }

  Future<void> _pollOnce() async {
    final vaultId = _vaultId;
    if (vaultId == null || _busy) return;
    _busy = true;
    try {
      final core = await LocusCore.ensureInitialized();
      if (_vaultId != vaultId || !_enabled) return;
      final actions = await core.mcpTakeUiActions(vaultId);
      for (final action in actions) {
        await _handleAction(core, vaultId, action);
      }
      _pollTick += 1;
      if (_pollTick % 3 == 0) {
        final status = await core.mcpStatus(vaultId);
        if (_vaultId == vaultId) {
          attention.value = McpAttention(
            enabled: status.enabled,
            running: status.running,
            pendingConnections: status.pendingConnections,
            pendingProposals: status.pendingProposals,
          );
          if (!status.enabled || !status.running) {
            _enabled = status.enabled && status.running;
            if (!_enabled) {
              _pollTimer?.cancel();
              _pollTimer = null;
            }
          }
        }
      }
    } catch (_) {
      // Keep polling; transient bridge failures must not break the workspace.
    } finally {
      _busy = false;
    }
  }

  Future<void> _handleAction(
    LocusCore core,
    String vaultId,
    mcp_bridge.McpUiActionInfo action,
  ) async {
    try {
      final raw = jsonDecode(action.argsJson);
      final args = raw is Map<String, dynamic> ? raw : <String, dynamic>{};
      Map<String, dynamic> result;
      switch (action.kind) {
        case 'open_note':
          final path = args['path'] as String? ?? '';
          final handler = openNoteHandler;
          if (handler == null) {
            throw StateError('Workspace is not ready to open notes');
          }
          await handler(path);
          result = <String, dynamic>{'path': path};
        case 'insert_at_selection':
          final text = args['text'] as String? ?? '';
          final handler = insertTextHandler;
          if (handler == null) {
            throw StateError('No active note editor');
          }
          final path = await handler(text);
          if (path == null) {
            throw StateError('No active note editor');
          }
          result = <String, dynamic>{'path': path};
        case 'run_command':
          final commandId = args['command_id'] as String? ?? '';
          final handler = runCommandHandler;
          if (handler == null) {
            throw StateError('Command registry is not ready');
          }
          await handler(commandId);
          result = <String, dynamic>{'command_id': commandId};
        default:
          throw StateError('Unknown UI action: ${action.kind}');
      }
      await core.mcpCompleteUiAction(
        vaultId,
        actionId: action.id,
        ok: true,
        resultJson: jsonEncode(result),
      );
    } catch (err) {
      await core.mcpCompleteUiAction(
        vaultId,
        actionId: action.id,
        ok: false,
        error: '$err',
      );
    }
  }

  void setActiveNote(String? path, String? title) {
    _activePath = path;
    _activeTitle = title;
    if (path == null) {
      _selectionStart = null;
      _selectionEnd = null;
      _selectionText = null;
    }
    scheduleContextPush();
  }

  void setSelection({
    required String? path,
    int? start,
    int? end,
    String? text,
  }) {
    if (path == null) return;
    _activePath = path;
    _selectionStart = start;
    _selectionEnd = end;
    _selectionText = text;
    scheduleContextPush();
  }

  void setCommandsJson(String commandsJson) {
    _commandsJson = commandsJson;
    scheduleContextPush();
  }

  void scheduleContextPush({bool immediate = false}) {
    if (!_enabled || _vaultId == null) return;
    _contextTimer?.cancel();
    if (immediate) {
      unawaited(_pushContext());
      return;
    }
    _contextTimer = Timer(const Duration(milliseconds: 300), () {
      unawaited(_pushContext());
    });
  }

  Future<void> _pushContext() async {
    final vaultId = _vaultId;
    if (vaultId == null || !_enabled) return;
    try {
      final core = await LocusCore.ensureInitialized();
      await core.mcpSetActiveContext(
        vaultId,
        path: _activePath,
        title: _activeTitle,
        selectionStart: _selectionStart,
        selectionEnd: _selectionEnd,
        selectionText: _selectionText,
        commandsJson: _commandsJson,
      );
    } catch (_) {
      // Context push is best-effort.
    }
  }

  Future<void> refreshAttentionOnly() async {
    await refreshStatus();
  }
}
