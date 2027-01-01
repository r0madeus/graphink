import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/locus_core.dart';
import 'package:path/path.dart' as p;

class _LineReader {
  _LineReader(Stream<List<int>> stream) {
    _subscription = stream
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
      if (_waiters.isNotEmpty) {
        _waiters.removeAt(0).complete(line);
      } else {
        _buffer.add(line);
      }
    });
  }

  late final StreamSubscription<String> _subscription;
  final List<String> _buffer = <String>[];
  final List<Completer<String>> _waiters = <Completer<String>>[];

  Future<String> next() {
    if (_buffer.isNotEmpty) {
      return Future<String>.value(_buffer.removeAt(0));
    }
    final completer = Completer<String>();
    _waiters.add(completer);
    return completer.future.timeout(const Duration(seconds: 10));
  }

  Future<void> close() => _subscription.cancel();
}

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  test(
    'MCP bridge: approval, proposal flow, accept and undo through Dart core',
    () async {
      final temp = await Directory.systemTemp.createTemp('locus_mcp_test_');
      addTearDown(() async {
        if (await temp.exists()) await temp.delete(recursive: true);
      });
      final vault = Directory(p.join(temp.path, 'vault'));
      await vault.create(recursive: true);
      await File(p.join(vault.path, 'Not.md')).writeAsString('# Not\n\nMerhaba\n');

      final core = await LocusCore.ensureInitialized();
      final info = await core.openVault(vault.path);
      final vaultId = info.vaultId;
      addTearDown(() => core.closeVault(vaultId));

      final status = await core.mcpSetEnabled(vaultId, enabled: true);
      expect(status.enabled, isTrue);
      expect(status.running, isTrue);
      expect(status.endpoint, isNotNull);

      final socket = await Socket.connect(
        InternetAddress(status.endpoint!, type: InternetAddressType.unix),
        0,
      );
      final reader = _LineReader(socket);
      addTearDown(() async {
        await reader.close();
        socket.destroy();
      });

      socket.write(
        '${jsonEncode(<String, dynamic>{'type': 'hello', 'client_name': 'Dart Test'})}\n',
      );
      await socket.flush();

      // Wait for the pending request to appear, then approve as proposer.
      List<dynamic> pending = const <dynamic>[];
      for (var i = 0; i < 100; i++) {
        pending = await core.mcpListPendingConnections(vaultId);
        if (pending.isNotEmpty) break;
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
      expect(pending, isNotEmpty);
      final pendingId =
          (pending.first as dynamic).id as String;
      await core.mcpApproveConnection(
        vaultId,
        pendingId: pendingId,
        mode: 'proposer',
        writeScope: const <String>[],
      );
      final welcome =
          jsonDecode(await reader.next()) as Map<String, dynamic>;
      expect(welcome['type'], 'welcome');
      expect(welcome['mode'], 'proposer');

      Future<Map<String, dynamic>> rpc(
        int id,
        String method,
        Map<String, dynamic> params,
      ) async {
        socket.write(
          '${jsonEncode(<String, dynamic>{'jsonrpc': '2.0', 'id': id, 'method': method, 'params': params})}\n',
        );
        await socket.flush();
        return jsonDecode(await reader.next()) as Map<String, dynamic>;
      }

      final init = await rpc(1, 'initialize', <String, dynamic>{
        'protocolVersion': '2025-06-18',
        'capabilities': <String, dynamic>{},
        'clientInfo': <String, dynamic>{'name': 'dart-test', 'version': '1'},
      });
      expect((init['result'] as Map<String, dynamic>)['protocolVersion'], '2025-06-18');

      final list = await rpc(2, 'tools/list', <String, dynamic>{});
      final names = ((list['result'] as Map<String, dynamic>)['tools'] as List)
          .map((dynamic tool) => (tool as Map<String, dynamic>)['name'])
          .toList();
      expect(names, contains('search_notes'));
      expect(names, contains('edit_note'));
      expect(names, contains('propose_edit'));

      final search = await rpc(3, 'tools/call', <String, dynamic>{
        'name': 'search_notes',
        'arguments': <String, dynamic>{'query': 'Merhaba'},
      });
      final searchResult = search['result'] as Map<String, dynamic>;
      expect(searchResult['isError'], isFalse);
      expect(
        ((searchResult['structuredContent'] as Map<String, dynamic>)['total'] as num)
            .toInt(),
        greaterThanOrEqualTo(1),
      );

      // Proposer create_note becomes a pending proposal, not a write.
      final created = await rpc(4, 'tools/call', <String, dynamic>{
        'name': 'create_note',
        'arguments': <String, dynamic>{
          'path': 'Yeni.md',
          'content': '# Yeni\n\nÖneri içeriği\n',
        },
      });
      final createResult = created['result'] as Map<String, dynamic>;
      expect(createResult['isError'], isFalse);
      final structured =
          createResult['structuredContent'] as Map<String, dynamic>;
      expect(structured['status'], 'proposed');
      expect(File(p.join(vault.path, 'Yeni.md')).existsSync(), isFalse);

      final proposals = await core.mcpListProposals(vaultId);
      expect(proposals.length, 1);
      final proposal = proposals.single;
      expect(proposal.status, 'pending');
      expect(proposal.kind, 'create');
      expect(proposal.newContent, '# Yeni\n\nÖneri içeriği\n');

      final accepted = await core.mcpAcceptProposal(
        vaultId,
        proposalId: proposal.id,
      );
      expect(accepted.status, 'accepted');
      expect(File(p.join(vault.path, 'Yeni.md')).existsSync(), isTrue);

      final audit = await core.mcpListAudit(vaultId, limit: 20);
      final acceptEntry = audit.firstWhere(
        (entry) => entry.tool == 'proposal.accept',
      );
      expect(acceptEntry.undoable, isTrue);
      await core.mcpUndoAudit(vaultId, auditId: acceptEntry.id);
      expect(File(p.join(vault.path, 'Yeni.md')).existsSync(), isFalse);

      final stopped = await core.mcpSetEnabled(vaultId, enabled: false);
      expect(stopped.enabled, isFalse);
      expect(stopped.running, isFalse);
    },
    skip: Platform.isWindows
        ? 'Unix domain socket test runs on Unix CI only'
        : false,
  );
}
