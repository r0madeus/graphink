import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/bridge/generated/api/mcp_api.dart' as mcp_bridge;
import '../core/locus_core.dart';
import '../core/mcp_service.dart';
import '../core/text_diff.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'responsive_utils.dart';

/// Settings → AI access: MCP master switch, approved clients, connection
/// approvals, edit proposals (with diff preview), audit log with undo.
class McpSettingsSection extends StatefulWidget {
  const McpSettingsSection({required this.controller, super.key});

  final WorkspaceController controller;

  @override
  State<McpSettingsSection> createState() => _McpSettingsSectionState();
}

class _McpSettingsSectionState extends State<McpSettingsSection> {
  String? _vaultId;
  mcp_bridge.McpStatusInfo? _status;
  List<mcp_bridge.McpClientInfo> _clients = const <mcp_bridge.McpClientInfo>[];
  List<mcp_bridge.McpPendingConnectionInfo> _pending =
      const <mcp_bridge.McpPendingConnectionInfo>[];
  List<mcp_bridge.McpProposalInfo> _proposals =
      const <mcp_bridge.McpProposalInfo>[];
  List<mcp_bridge.McpAuditInfo> _audit = const <mcp_bridge.McpAuditInfo>[];
  Timer? _timer;
  bool _loading = true;
  bool _refreshing = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    _timer = Timer.periodic(const Duration(milliseconds: 1500), (_) {
      unawaited(_refresh(silent: true));
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh({bool silent = false}) async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final vaultId = _vaultId ?? await widget.controller.currentVaultId();
      if (vaultId == null) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      _vaultId = vaultId;
      final core = await LocusCore.ensureInitialized();
      final status = await core.mcpStatus(vaultId);
      final clients = await core.mcpListClients(vaultId);
      final pending = await core.mcpListPendingConnections(vaultId);
      final proposals = await core.mcpListProposals(vaultId);
      final audit = await core.mcpListAudit(vaultId, limit: 40);
      if (!mounted) return;
      setState(() {
        _status = status;
        _clients = clients;
        _pending = pending;
        _proposals = proposals;
        _audit = audit;
        _loading = false;
        _error = null;
      });
    } catch (err) {
      if (mounted && !silent) {
        setState(() {
          _loading = false;
          _error = '$err';
        });
      }
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _run(Future<void> Function(LocusCore core, String vaultId) action) async {
    final vaultId = _vaultId ?? await widget.controller.currentVaultId();
    if (vaultId == null || _busy) return;
    setState(() => _busy = true);
    try {
      final core = await LocusCore.ensureInitialized();
      await action(core, vaultId);
      await McpService.instance.refreshStatus();
    } catch (err) {
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            backgroundColor: AppTokens.overlay,
            content: Text(
              '${l10n.mcpSaveFailed}: $err',
              style: AppTheme.ui(size: AppTokens.textMeta),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
      await _refresh(silent: true);
    }
  }

  String _modeLabel(AppLocalizations l10n, String mode) {
    switch (mode) {
      case 'reader':
        return l10n.mcpModeReader;
      case 'writer':
        return l10n.mcpModeWriter;
      default:
        return l10n.mcpModeProposer;
    }
  }

  String _proposalKindLabel(AppLocalizations l10n, String kind) {
    switch (kind) {
      case 'create':
        return l10n.mcpProposalKindCreate;
      case 'append':
        return l10n.mcpProposalKindAppend;
      case 'rename':
        return l10n.mcpProposalKindRename;
      case 'trash':
        return l10n.mcpProposalKindTrash;
      default:
        return l10n.mcpProposalKindEdit;
    }
  }

  String _proposalStatusLabel(AppLocalizations l10n, String status) {
    switch (status) {
      case 'accepted':
        return l10n.mcpProposalAccepted;
      case 'rejected':
        return l10n.mcpProposalRejected;
      case 'failed':
        return l10n.mcpProposalFailed;
      default:
        return l10n.mcpModeProposer;
    }
  }

  List<String> _parseScope(String raw) => raw
      .split(',')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();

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

  Widget _panel({required Widget child, EdgeInsetsGeometry? padding}) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.space5,
        vertical: AppTokens.space1,
      ),
      child: Container(
        width: double.infinity,
        padding: padding ?? const EdgeInsets.all(AppTokens.space3),
        decoration: BoxDecoration(
          color: AppTokens.elevated.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          border: Border.all(color: AppTokens.borderSubtle),
        ),
        child: child,
      ),
    );
  }

  Widget _modeChips({
    required String selected,
    required ValueChanged<String> onSelected,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final modes = <String>['reader', 'proposer', 'writer'];
    return Wrap(
      spacing: AppTokens.space1 + 2,
      runSpacing: AppTokens.space1 + 2,
      children: [
        for (final mode in modes)
          ChoiceChip(
            label: Text(_modeLabel(l10n, mode)),
            selected: selected == mode,
            onSelected: _busy ? null : (_) => onSelected(mode),
          ),
      ],
    );
  }

  Future<(String, String, List<String>)?> _showClientDialog({
    required String title,
    String initialName = '',
    String initialMode = 'proposer',
    List<String> initialScope = const <String>[],
    bool askName = true,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final nameController = TextEditingController(text: initialName);
    final scopeController = TextEditingController(
      text: initialScope.join(', '),
    );
    var mode = initialMode;
    final result = await showDialog<(String, String, List<String>)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: AppTokens.overlay,
          title: Text(title, style: AppTheme.ui(size: AppTokens.textSection)),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (askName) ...[
                  TextField(
                    controller: nameController,
                    autofocus: true,
                    decoration: InputDecoration(labelText: l10n.mcpClientName),
                    style: AppTheme.ui(size: AppTokens.textBody),
                  ),
                  const SizedBox(height: AppTokens.space3),
                ],
                Text(
                  l10n.mcpModeReaderDesc,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkMuted,
                  ),
                ),
                const SizedBox(height: AppTokens.space2),
                Wrap(
                  spacing: AppTokens.space2,
                  runSpacing: AppTokens.space1,
                  children: [
                    for (final m in <String>['reader', 'proposer', 'writer'])
                      ChoiceChip(
                        label: Text(_modeLabel(l10n, m)),
                        selected: mode == m,
                        onSelected: (_) =>
                            setDialogState(() => mode = m),
                      ),
                  ],
                ),
                const SizedBox(height: AppTokens.space2),
                Text(
                  mode == 'reader'
                      ? l10n.mcpModeReaderDesc
                      : mode == 'writer'
                      ? l10n.mcpModeWriterDesc
                      : l10n.mcpModeProposerDesc,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkMuted,
                  ),
                ),
                const SizedBox(height: AppTokens.space3),
                TextField(
                  controller: scopeController,
                  decoration: InputDecoration(
                    labelText: l10n.mcpWriteScope,
                    helperText: l10n.mcpWriteScopeHint,
                    helperMaxLines: 3,
                  ),
                  style: AppTheme.ui(size: AppTokens.textBody),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () {
                final name = nameController.text.trim();
                if (askName && name.isEmpty) return;
                Navigator.of(dialogContext).pop((
                  name,
                  mode,
                  _parseScope(scopeController.text),
                ));
              },
              child: Text(l10n.save),
            ),
          ],
        ),
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 400), () {
      nameController.dispose();
      scopeController.dispose();
    });
    return result;
  }

  Future<void> _showTokenDialog(String token) async {
    final l10n = AppLocalizations.of(context)!;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(
          l10n.mcpTokenTitle,
          style: AppTheme.ui(size: AppTokens.textSection),
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.mcpTokenBody,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: AppTokens.space3),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppTokens.space2),
                decoration: BoxDecoration(
                  color: AppTokens.codeBg,
                  borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                ),
                child: SelectableText(
                  token,
                  style: AppTheme.mono(size: AppTokens.textKicker),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              unawaited(Clipboard.setData(ClipboardData(text: token)));
            },
            icon: const Icon(LucideIcons.copy, size: AppTokens.iconXs),
            label: Text(l10n.mcpCopyCommand),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.close),
          ),
        ],
      ),
    );
  }

  Future<void> _addClient() async {
    final l10n = AppLocalizations.of(context)!;
    final result = await _showClientDialog(title: l10n.mcpAddClient);
    if (result == null) return;
    await _run((core, vaultId) async {
      final created = await core.mcpAddClient(
        vaultId,
        name: result.$1,
        mode: result.$2,
        writeScope: result.$3,
      );
      if (mounted) await _showTokenDialog(created.token);
    });
  }

  Future<void> _editClientScope(
    mcp_bridge.McpClientInfo client,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final result = await _showClientDialog(
      title: l10n.mcpWriteScope,
      initialMode: client.mode,
      initialScope: client.writeScope,
      askName: false,
    );
    if (result == null) return;
    await _run((core, vaultId) async {
      await core.mcpUpdateClient(
        vaultId,
        clientId: client.id,
        mode: result.$2,
        writeScope: result.$3,
      );
    });
  }

  Future<void> _approvePending(
    mcp_bridge.McpPendingConnectionInfo pending,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final result = await _showClientDialog(
      title: l10n.mcpPendingConnectionItem(pending.clientName),
      initialName: pending.clientName,
      initialMode: 'proposer',
      askName: false,
    );
    if (result == null) return;
    await _run((core, vaultId) async {
      await core.mcpApproveConnection(
        vaultId,
        pendingId: pending.id,
        mode: result.$2,
        writeScope: result.$3,
      );
    });
  }

  String _shimCommand(AppLocalizations l10n, String rootPath) {
    final flatpakId = currentFlatpakAppId();
    if (flatpakId != null) {
      return buildFlatpakMcpShimCommand(
        appId: flatpakId,
        vaultPath: rootPath,
      );
    }
    var command = l10n.mcpShimCommand(rootPath);
    try {
      final exeDir = p.dirname(Platform.resolvedExecutable);
      final binaryName = Platform.isWindows ? 'locus-mcp.exe' : 'locus-mcp';
      final candidate = p.join(exeDir, binaryName);
      if (File(candidate).existsSync()) {
        command = command.replaceFirst('locus-mcp', '"$candidate"');
      }
    } catch (_) {
      // Keep the plain PATH command when the executable path is unavailable.
    }
    return command;
  }

  Future<void> _copyText(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        backgroundColor: AppTokens.overlay,
        content: Text(
          l10n.mcpCopied,
          style: AppTheme.ui(size: AppTokens.textMeta),
        ),
      ),
    );
  }

  Widget _diffPreview(
    mcp_bridge.McpProposalInfo proposal,
    AppLocalizations l10n,
  ) {
    if (proposal.newContent == null) {
      return Text(
        proposal.newPath != null
            ? '${proposal.path} → ${proposal.newPath}'
            : proposal.path,
        style: AppTheme.mono(size: AppTokens.textKicker),
      );
    }
    final oldText = proposal.oldContent ?? '';
    final newText = proposal.newContent!;
    final lines = compactDiff(
      diffTextLines(oldText, newText),
      context: 2,
      maxLines: 80,
    );
    if (lines.isEmpty) {
      return Text(
        l10n.mcpNoProposals,
        style: AppTheme.ui(
          size: AppTokens.textKicker,
          color: AppTokens.inkMuted,
        ),
      );
    }
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxHeight: 220),
      padding: const EdgeInsets.all(AppTokens.space2),
      decoration: BoxDecoration(
        color: AppTokens.codeBg,
        borderRadius: BorderRadius.circular(AppTokens.radiusXs),
        border: Border.all(color: AppTokens.borderSubtle),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final line in lines)
              Container(
                color: switch (line.type) {
                  DiffLineType.delete =>
                    AppTokens.signalRec.withValues(alpha: 0.12),
                  DiffLineType.insert =>
                    AppTokens.statusOk.withValues(alpha: 0.12),
                  DiffLineType.equal => Colors.transparent,
                },
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space1,
                  vertical: 1,
                ),
                child: Text(
                  switch (line.type) {
                    DiffLineType.delete => '- ${line.text}',
                    DiffLineType.insert => '+ ${line.text}',
                    DiffLineType.equal => '  ${line.text}',
                  },
                  style: AppTheme.mono(size: AppTokens.textKicker),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _proposalCard(
    BuildContext context,
    AppLocalizations l10n,
    mcp_bridge.McpProposalInfo proposal, {
    required bool pending,
  }) {
    return _panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_proposalKindLabel(l10n, proposal.kind)} · ${proposal.path}',
                  style: AppTheme.ui(
                    size: AppTokens.textBody,
                    weight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                pending
                    ? proposal.diffStats
                    : _proposalStatusLabel(l10n, proposal.status),
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: pending ? AppTokens.inkMuted : AppTokens.inkSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.space1),
          Text(
            proposal.summary,
            style: AppTheme.ui(
              size: AppTokens.textKicker,
              color: AppTokens.inkSecondary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            l10n.mcpProposalBy(proposal.clientName),
            style: AppTheme.ui(
              size: AppTokens.textKicker,
              color: AppTokens.inkMuted,
            ),
          ),
          if (proposal.resolutionNote != null &&
              proposal.resolutionNote!.isNotEmpty) ...[
            const SizedBox(height: AppTokens.space1),
            Text(
              proposal.resolutionNote!,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.signalRec,
              ),
            ),
          ],
          if (pending) ...[
            const SizedBox(height: AppTokens.space2),
            _diffPreview(proposal, l10n),
            const SizedBox(height: AppTokens.space2),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => _run((core, vaultId) async {
                          await core.mcpRejectProposal(
                            vaultId,
                            proposalId: proposal.id,
                          );
                        }),
                  child: Text(l10n.mcpReject),
                ),
                const SizedBox(width: AppTokens.space1),
                FilledButton(
                  onPressed: _busy
                      ? null
                      : () => _run((core, vaultId) async {
                          await core.mcpAcceptProposal(
                            vaultId,
                            proposalId: proposal.id,
                          );
                        }),
                  child: Text(l10n.mcpAccept),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(AppTokens.space6),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    final status = _status;
    final rootPath = widget.controller.snapshot.rootPath;
    final enabled = status?.enabled ?? false;
    final running = status?.running ?? false;
    final pendingProposals = _proposals
        .where((p) => p.status == 'pending')
        .toList(growable: false);
    final resolvedProposals = _proposals
        .where((p) => p.status != 'pending')
        .take(6)
        .toList(growable: false);
    final clients = _clients;
    final touch = isTouchLayout(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle(l10n.settingsAi),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space5,
            vertical: AppTokens.space2,
          ),
          child: Text(
            l10n.settingsAiDesc,
            style: AppTheme.ui(
              size: AppTokens.textKicker,
              color: AppTokens.inkMuted,
              height: 1.4,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space5,
            vertical: AppTokens.space2,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.mcpEnable,
                      style: AppTheme.ui(size: AppTokens.textBody),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      l10n.mcpEnableDesc,
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkMuted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppTokens.space2),
              Switch(
                value: enabled,
                onChanged: _busy
                    ? null
                    : (value) => _run((core, vaultId) async {
                        await core.mcpSetEnabled(vaultId, enabled: value);
                      }),
              ),
            ],
          ),
        ),
        if (_error != null)
          _panel(
            child: Text(
              _error!,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.signalRec,
              ),
            ),
          ),
        _panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    running ? LucideIcons.circleCheck : LucideIcons.triangleAlert,
                    size: AppTokens.iconSm,
                    color: running ? AppTokens.statusOk : AppTokens.inkMuted,
                  ),
                  const SizedBox(width: AppTokens.space2),
                  Text(
                    running ? l10n.mcpStatusRunning : l10n.mcpStatusStopped,
                    style: AppTheme.ui(
                      size: AppTokens.textMeta,
                      weight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              if (status?.endpoint != null) ...[
                const SizedBox(height: AppTokens.space1),
                SelectableText(
                  l10n.mcpEndpointLabel(status!.endpoint!),
                  style: AppTheme.mono(size: AppTokens.textKicker),
                ),
              ],
              const SizedBox(height: AppTokens.space2),
              Text(
                l10n.mcpDefaultModeHint,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
        if (rootPath.isNotEmpty && !widget.controller.snapshot.isSample) ...[
          const SizedBox(height: AppTokens.space3),
          _sectionTitle(l10n.mcpShimTitle),
          _panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.mcpShimHint,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkMuted,
                  ),
                ),
                const SizedBox(height: AppTokens.space2),
                Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        _shimCommand(l10n, rootPath),
                        style: AppTheme.mono(size: AppTokens.textKicker),
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.mcpCopyCommand,
                      icon: const Icon(
                        LucideIcons.copy,
                        size: AppTokens.iconSm,
                      ),
                      onPressed: () =>
                          _copyText(_shimCommand(l10n, rootPath)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppTokens.space3),
        _sectionTitle(l10n.mcpPendingConnections),
        if (_pending.isEmpty)
          _panel(
            child: Text(
              l10n.mcpNoPendingConnections,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
              ),
            ),
          )
        else
          for (final pending in _pending)
            _panel(
              child: Row(
                children: [
                  const Icon(LucideIcons.shield, size: AppTokens.iconSm),
                  const SizedBox(width: AppTokens.space2),
                  Expanded(
                    child: Text(
                      l10n.mcpPendingConnectionItem(pending.clientName),
                      style: AppTheme.ui(size: AppTokens.textBody),
                    ),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run((core, vaultId) async {
                            await core.mcpRejectConnection(
                              vaultId,
                              pendingId: pending.id,
                            );
                          }),
                    child: Text(l10n.mcpReject),
                  ),
                  const SizedBox(width: AppTokens.space1),
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _approvePending(pending),
                    child: Text(l10n.mcpApprove),
                  ),
                ],
              ),
            ),
        const SizedBox(height: AppTokens.space3),
        _sectionTitle(l10n.mcpProposals),
        if (pendingProposals.isEmpty)
          _panel(
            child: Text(
              l10n.mcpNoProposals,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
              ),
            ),
          )
        else
          for (final proposal in pendingProposals)
            _proposalCard(context, l10n, proposal, pending: true),
        if (resolvedProposals.isNotEmpty) ...[
          const SizedBox(height: AppTokens.space3),
          _sectionTitle(l10n.mcpResolvedProposals),
          for (final proposal in resolvedProposals)
            _proposalCard(context, l10n, proposal, pending: false),
        ],
        const SizedBox(height: AppTokens.space3),
        _sectionTitle(l10n.mcpClients),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space5,
            vertical: AppTokens.space1,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _addClient,
              icon: const Icon(LucideIcons.plus, size: AppTokens.iconSm),
              label: Text(l10n.mcpAddClient),
            ),
          ),
        ),
        if (clients.isEmpty)
          _panel(
            child: Text(
              l10n.mcpNoClients,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
              ),
            ),
          )
        else
          for (final client in clients)
            _panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(LucideIcons.bot, size: AppTokens.iconSm),
                      const SizedBox(width: AppTokens.space2),
                      Expanded(
                        child: Text(
                          client.name,
                          style: AppTheme.ui(
                            size: AppTokens.textBody,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (client.revoked)
                        Text(
                          l10n.mcpRevoked,
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            color: AppTokens.signalRec,
                          ),
                        ),
                      IconButton(
                        tooltip: l10n.mcpWriteScope,
                        icon: const Icon(
                          LucideIcons.shield,
                          size: AppTokens.iconSm,
                        ),
                        onPressed: _busy
                            ? null
                            : () => _editClientScope(client),
                      ),
                      IconButton(
                        tooltip: client.revoked
                            ? l10n.mcpUnrevoke
                            : l10n.mcpRevoke,
                        icon: Icon(
                          client.revoked
                              ? LucideIcons.refreshCw
                              : LucideIcons.triangleAlert,
                          size: AppTokens.iconSm,
                        ),
                        onPressed: _busy
                            ? null
                            : () => _run((core, vaultId) async {
                                await core.mcpSetClientRevoked(
                                  vaultId,
                                  clientId: client.id,
                                  revoked: !client.revoked,
                                );
                              }),
                      ),
                      IconButton(
                        tooltip: l10n.mcpRemove,
                        icon: const Icon(
                          LucideIcons.trash2,
                          size: AppTokens.iconSm,
                        ),
                        onPressed: _busy
                            ? null
                            : () => _run((core, vaultId) async {
                                await core.mcpRemoveClient(
                                  vaultId,
                                  clientId: client.id,
                                );
                              }),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTokens.space1),
                  _modeChips(
                    selected: client.mode,
                    onSelected: (mode) => _run((core, vaultId) async {
                      await core.mcpUpdateClient(
                        vaultId,
                        clientId: client.id,
                        mode: mode,
                        writeScope: client.writeScope,
                      );
                    }),
                  ),
                  const SizedBox(height: AppTokens.space1),
                  Text(
                    client.writeScope.isEmpty
                        ? l10n.mcpScopeWholeVault
                        : l10n.mcpScopeFolders(client.writeScope.join(', ')),
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                  if (client.lastUsedAtMs != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      '${DateTime.fromMillisecondsSinceEpoch(client.lastUsedAtMs!).toLocal()}',
                      style: AppTheme.ui(
                        size: AppTokens.textKicker,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
        const SizedBox(height: AppTokens.space3),
        _sectionTitle(l10n.mcpAuditLog),
        if (_audit.isEmpty)
          _panel(
            child: Text(
              l10n.mcpNoAudit,
              style: AppTheme.ui(
                size: AppTokens.textKicker,
                color: AppTokens.inkMuted,
              ),
            ),
          )
        else
          for (final entry in _audit.take(20))
            _panel(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${entry.tool} · ${entry.clientName}',
                          style: AppTheme.ui(
                            size: AppTokens.textMeta,
                            weight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          entry.summary,
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            color: AppTokens.inkSecondary,
                          ),
                        ),
                        if (entry.message != null &&
                            entry.message!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            entry.message!,
                            style: AppTheme.ui(
                              size: AppTokens.textKicker,
                              color: entry.status == 'error'
                                  ? AppTokens.signalRec
                                  : AppTokens.inkMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (entry.undoable)
                    TextButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _run((core, vaultId) async {
                              await core.mcpUndoAudit(
                                vaultId,
                                auditId: entry.id,
                              );
                            }),
                      icon: const Icon(
                        LucideIcons.undo2,
                        size: AppTokens.iconXs,
                      ),
                      label: Text(l10n.mcpUndo),
                    ),
                ],
              ),
            ),
        SizedBox(height: touch ? AppTokens.space8 : AppTokens.space5),
      ],
    );
  }
}
