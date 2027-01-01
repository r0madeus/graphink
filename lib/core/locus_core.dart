import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'bridge/generated/api/core_api.dart' as core_api;
import 'bridge/generated/api/note_api.dart' as note_bridge;
import 'bridge/generated/api/plugin_api.dart' as plugin_bridge;
import 'bridge/generated/api/syndication_api.dart' as syndication_bridge;
import 'bridge/generated/api/vault_api.dart' as rust;
import 'bridge/generated/frb_generated.dart';
import 'legacy_migration.dart';
import 'vault_state_store.dart';

/// Thin Dart facade over the native Rust core (flutter_rust_bridge).
///
/// The Rust side owns vault storage, watching, atomic writes, operations and
/// (in later milestones) parsing and indexing. Callers must await
/// [ensureInitialized] before using any bridge call.
class LocusCore {
  LocusCore._();

  static final LocusCore instance = LocusCore._();
  static Future<LocusCore>? _initFuture;

  bool _initialized = false;
  final Map<String, Future<String>> _vaultIdByRoot = <String, Future<String>>{};
  final Map<String, String> _rootByVaultId = <String, String>{};

  static Future<LocusCore> ensureInitialized() {
    final existing = _initFuture;
    if (existing != null) return existing;
    final future = instance._initialize().then((_) => instance);
    _initFuture = future;
    return future;
  }

  /// Synchronous readiness check for callers that only need to await
  /// [ensureInitialized] when the Rust core has not started yet.
  static bool get isInitialized => instance._initialized;

  Future<void> _initialize() async {
    if (_initialized) return;
    LegacyMigration.migrateDesktopAppDirs();
    await RustLib.init();
    final dirs = await _resolveDirs();
    await core_api.initCore(
      config: rust.CoreConfig(
        appDataDir: dirs.appDataDir,
        cacheDir: dirs.cacheDir,
      ),
    );
    syndication_bridge.rssWarmUp();
    _initialized = true;
  }

  Future<_CoreDirs> _resolveDirs() async {
    final isFlutterTest =
        Platform.environment['FLUTTER_TEST'] == 'true' ||
        Platform.environment.containsKey('FLUTTER_TEST');
    if (!isFlutterTest) {
      try {
        final support = await getApplicationSupportDirectory();
        final cache = await getApplicationCacheDirectory();
        return _CoreDirs(
          appDataDir: p.join(support.path, 'locus'),
          cacheDir: p.join(cache.path, 'locus'),
        );
      } catch (_) {
        // Fall through to environment-based paths (e.g. headless tests).
      }
    }
    if (isFlutterTest) {
      final base = p.join(Directory.systemTemp.path, 'locus_core_test');
      return _CoreDirs(
        appDataDir: p.join(base, 'data'),
        cacheDir: p.join(base, 'cache'),
      );
    }
    final env = Platform.environment;
    final home = env['HOME'] ?? env['USERPROFILE'];
    if (Platform.isWindows) {
      final appData =
          env['APPDATA'] ??
          (home == null
              ? Directory.systemTemp.path
              : p.join(home, 'AppData', 'Roaming'));
      final local =
          env['LOCALAPPDATA'] ??
          (home == null
              ? Directory.systemTemp.path
              : p.join(home, 'AppData', 'Local'));
      return _CoreDirs(
        appDataDir: p.join(appData, 'locus'),
        cacheDir: p.join(local, 'locus', 'cache'),
      );
    }
    if (Platform.isMacOS) {
      final base = home ?? Directory.systemTemp.path;
      return _CoreDirs(
        appDataDir: p.join(base, 'Library', 'Application Support', 'locus'),
        cacheDir: p.join(base, 'Library', 'Caches', 'locus'),
      );
    }
    final base = home ?? Directory.systemTemp.path;
    final xdgData = env['XDG_DATA_HOME'];
    final xdgCache = env['XDG_CACHE_HOME'];
    return _CoreDirs(
      appDataDir: p.join(xdgData ?? p.join(base, '.local', 'share'), 'locus'),
      cacheDir: p.join(xdgCache ?? p.join(base, '.cache'), 'locus'),
    );
  }

  /// Opens (or reopens) a vault directory and returns its session info.
  Future<rust.VaultInfo> openVault(String rootPath) async {
    await ensureInitialized();
    final normalized = p.normalize(rootPath);
    await VaultStateStore.migrateLegacyDir(normalized);
    final info = await rust.openVault(root: normalized);
    final canonical = p.normalize(info.root);
    _vaultIdByRoot[normalized] = Future<String>.value(info.vaultId);
    _vaultIdByRoot[canonical] = Future<String>.value(info.vaultId);
    _rootByVaultId[info.vaultId] = normalized;
    return info;
  }

  /// Returns the open vault id for [rootPath], opening the vault if needed.
  Future<String> ensureVaultId(String rootPath) async {
    await ensureInitialized();
    final normalized = p.normalize(rootPath);
    final existing = _vaultIdByRoot[normalized];
    if (existing != null) return existing;
    await VaultStateStore.migrateLegacyDir(normalized);
    final future = rust.openVault(root: normalized).then((info) {
      final canonical = p.normalize(info.root);
      _vaultIdByRoot[canonical] = Future<String>.value(info.vaultId);
      _rootByVaultId[info.vaultId] = normalized;
      return info.vaultId;
    });
    _vaultIdByRoot[normalized] = future;
    try {
      return await future;
    } catch (_) {
      _vaultIdByRoot.remove(normalized);
      rethrow;
    }
  }

  String? rootForVault(String vaultId) => _rootByVaultId[vaultId];

  Future<List<rust.FileEntry>> listTree(String vaultId) {
    return rust.listTree(vaultId: vaultId);
  }

  Future<void> closeVault(String vaultId) async {
    await rust.closeVault(vaultId: vaultId);
    final root = _rootByVaultId.remove(vaultId);
    if (root != null) {
      _vaultIdByRoot.remove(root);
    }
  }

  Future<List<rust.MarkdownFileData>> readMarkdownFiles(String vaultId) {
    return rust.readMarkdownFiles(vaultId: vaultId);
  }

  Future<rust.ReadTextResult> readText(String vaultId, String path) {
    return rust.readText(vaultId: vaultId, path: path);
  }

  Future<rust.WriteResult> writeNote(
    String vaultId, {
    required String path,
    required String content,
    String? expectedSha256,
  }) {
    return rust.writeNote(
      vaultId: vaultId,
      path: path,
      content: content,
      expectedSha256: expectedSha256,
    );
  }

  Future<rust.FileEntry> createNote(
    String vaultId, {
    required String path,
    required String content,
  }) {
    return rust.createNote(vaultId: vaultId, path: path, content: content);
  }

  Future<rust.FileEntry> createFolder(String vaultId, String path) {
    return rust.createFolder(vaultId: vaultId, path: path);
  }

  Future<rust.RenameResult> renameEntry(
    String vaultId, {
    required String oldPath,
    required String newPath,
    bool updateLinks = true,
  }) {
    return rust.renameEntry(
      vaultId: vaultId,
      oldPath: oldPath,
      newPath: newPath,
      updateLinks: updateLinks,
    );
  }

  Future<rust.TrashResult> moveToTrash(String vaultId, String path) {
    return rust.moveToTrash(vaultId: vaultId, path: path);
  }

  Future<void> deletePermanently(String vaultId, String path) {
    return rust.deletePermanently(vaultId: vaultId, path: path);
  }

  Future<rust.FileEntry> restoreFromTrash(
    String vaultId,
    String trashPath, {
    String? targetPath,
  }) {
    return rust.restoreFromTrash(
      vaultId: vaultId,
      trashPath: trashPath,
      targetPath: targetPath,
    );
  }

  Future<List<String>> listTrash(String vaultId) {
    return rust.listTrash(vaultId: vaultId);
  }

  Future<List<rust.RecoveryEntry>> listRecovery(String vaultId, String path) {
    return rust.listRecovery(vaultId: vaultId, path: path);
  }

  Future<rust.WriteResult> restoreRecovery(
    String vaultId,
    String path,
    String snapshotId,
  ) {
    return rust.restoreRecovery(
      vaultId: vaultId,
      path: path,
      snapshotId: snapshotId,
    );
  }

  Future<String> readRecovery(String vaultId, String path, String snapshotId) {
    return rust.readRecovery(
      vaultId: vaultId,
      path: path,
      snapshotId: snapshotId,
    );
  }

  Stream<rust.VaultEvent> watchVault(String vaultId) {
    return rust.watchVault(vaultId: vaultId);
  }

  Future<note_bridge.IndexSyncSummary> syncIndex(String vaultId) {
    return note_bridge.syncIndex(vaultId: vaultId);
  }

  Future<List<note_bridge.ParsedNote>> syncVaultNotes(String vaultId) {
    return note_bridge.syncVaultNotes(vaultId: vaultId);
  }

  Future<List<note_bridge.ParsedNote>> listNotes(String vaultId) {
    return note_bridge.listNotes(vaultId: vaultId);
  }

  Future<note_bridge.ParsedNote?> refreshNote(String vaultId, String path) {
    return note_bridge.refreshNote(vaultId: vaultId, path: path);
  }

  Future<note_bridge.SearchResults> searchNotes(
    String vaultId,
    String query, {
    int limit = 50,
    int offset = 0,
  }) {
    return note_bridge.searchNotes(
      vaultId: vaultId,
      query: query,
      limit: limit,
      offset: offset,
    );
  }

  Future<List<note_bridge.QuickSwitchEntry>> quickSwitch(
    String vaultId,
    String query, {
    List<String> recentPaths = const <String>[],
    int limit = 20,
  }) {
    return note_bridge.quickSwitch(
      vaultId: vaultId,
      query: query,
      recentPaths: recentPaths,
      limit: limit,
    );
  }

  Future<List<note_bridge.BacklinkEntry>> backlinks(
    String vaultId,
    String path,
  ) {
    return note_bridge.backlinks(vaultId: vaultId, path: path);
  }

  Future<List<note_bridge.OutgoingLinkEntry>> outgoingLinks(
    String vaultId,
    String path,
  ) {
    return note_bridge.outgoingLinks(vaultId: vaultId, path: path);
  }

  Future<List<note_bridge.UnlinkedMentionEntry>> unlinkedMentions(
    String vaultId,
    String path,
  ) {
    return note_bridge.unlinkedMentions(vaultId: vaultId, path: path);
  }

  Future<List<note_bridge.TagCount>> tagsWithCounts(String vaultId) {
    return note_bridge.tagsWithCounts(vaultId: vaultId);
  }

  Future<List<note_bridge.OutlineEntry>> noteOutline(
    String vaultId,
    String path,
  ) {
    return note_bridge.noteOutline(vaultId: vaultId, path: path);
  }

  Future<List<note_bridge.PropertySummary>> allProperties(String vaultId) {
    return note_bridge.allProperties(vaultId: vaultId);
  }

  Future<List<plugin_bridge.PluginInfo>> listPlugins(String vaultId) {
    return plugin_bridge.listPlugins(vaultId: vaultId);
  }

  Future<List<plugin_bridge.PluginInfo>> reloadPlugins(String vaultId) {
    return plugin_bridge.reloadPlugins(vaultId: vaultId);
  }

  Future<plugin_bridge.PluginInfo> setPluginEnabled(
    String vaultId,
    String pluginId,
    bool enabled, {
    List<String>? permissions,
  }) {
    return plugin_bridge.setPluginEnabled(
      vaultId: vaultId,
      pluginId: pluginId,
      enabled: enabled,
      permissions: permissions,
    );
  }

  Future<String> invokePluginCommand(
    String vaultId,
    String pluginId,
    String commandId,
  ) {
    return plugin_bridge.invokePluginCommand(
      vaultId: vaultId,
      pluginId: pluginId,
      commandId: commandId,
    );
  }

  Future<void> pluginUiEvent(
    String vaultId,
    String pluginId,
    String viewId,
    String eventJson,
  ) {
    return plugin_bridge.pluginUiEvent(
      vaultId: vaultId,
      pluginId: pluginId,
      viewId: viewId,
      eventJson: eventJson,
    );
  }

  Future<List<plugin_bridge.PluginEvent>> pluginDrainEvents(String vaultId) {
    return plugin_bridge.pluginDrainEvents(vaultId: vaultId);
  }

  Future<String> pluginGetData(String vaultId, String pluginId) {
    return plugin_bridge.pluginGetData(vaultId: vaultId, pluginId: pluginId);
  }

  Future<void> pluginSaveData(
    String vaultId,
    String pluginId,
    String dataJson,
  ) {
    return plugin_bridge.pluginSaveData(
      vaultId: vaultId,
      pluginId: pluginId,
      dataJson: dataJson,
    );
  }

  Future<void> pluginDispatchEvent(
    String vaultId,
    String eventName,
    String payloadJson,
  ) {
    return plugin_bridge.pluginDispatchEvent(
      vaultId: vaultId,
      eventName: eventName,
      payloadJson: payloadJson,
    );
  }

  Future<plugin_bridge.PluginCodeBlockResult?> pluginRenderCodeBlock(
    String vaultId,
    String language,
    String source,
    String contextJson,
  ) {
    return plugin_bridge.pluginRenderCodeBlock(
      vaultId: vaultId,
      language: language,
      source: source,
      contextJson: contextJson,
    );
  }

  Future<void> pluginSetEditorState(
    String vaultId,
    String path,
    String content,
    int selectionStart,
    int selectionEnd,
  ) {
    return plugin_bridge.pluginSetEditorState(
      vaultId: vaultId,
      path: path,
      content: content,
      selectionStart: selectionStart,
      selectionEnd: selectionEnd,
    );
  }

  Future<plugin_bridge.PluginInfo> pluginInstallFromDir(
    String vaultId,
    String sourceDir,
  ) {
    return plugin_bridge.pluginInstallFromDir(
      vaultId: vaultId,
      sourceDir: sourceDir,
    );
  }

  Future<List<plugin_bridge.PluginInfo>> pluginUninstall(
    String vaultId,
    String pluginId,
  ) {
    return plugin_bridge.pluginUninstall(vaultId: vaultId, pluginId: pluginId);
  }

  Future<rust.BackupInfo> backupVault(String vaultId, String destZip) {
    return rust.backupVault(vaultId: vaultId, destZip: destZip);
  }

  Future<rust.RestoreInfo> restoreBackupZip(String zipPath, String targetDir) {
    return rust.restoreBackupZip(zipPath: zipPath, targetDir: targetDir);
  }

  Future<rust.VaultHealthReport> checkVaultHealth(String vaultId) {
    return rust.checkVaultHealth(vaultId: vaultId);
  }
}

class _CoreDirs {
  const _CoreDirs({required this.appDataDir, required this.cacheDir});
  final String appDataDir;
  final String cacheDir;
}
