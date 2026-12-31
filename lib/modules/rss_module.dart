import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/commands.dart';
import '../core/module.dart';
import '../core/rss/rss.dart';
import '../core/settings.dart';
import '../state/workspace_controller.dart';
import '../theme/app_tokens.dart';
import '../ui/home/home_widgets.dart';
import '../ui/rss_reader_view.dart';
import 'builtin_modules.dart';

/// Runtime controller for [RssReaderModule]:
/// - Lazily binds an [RssService] to the active vault's `.locus/rss/` store
/// - Tracks unread count for the status bar
/// - Schedules periodic refreshes on desktop and foreground stale-checks on mobile
/// - Cleans up all timers, observers, and HTTP clients on module disable (LIFO)
class RssModuleRuntime extends ChangeNotifier with WidgetsBindingObserver {
  RssModuleRuntime({
    required this.controller,
    required this.settings,
    this.onStatusChanged,
  });

  final WorkspaceController controller;
  final SettingsStore settings;
  final VoidCallback? onStatusChanged;

  RssService? _service;
  String _boundVaultPath = '';
  Timer? _desktopTimer;
  DateTime? _lastAutoRefreshAt;
  int _unreadCount = 0;
  bool _disposed = false;
  bool _observerAttached = false;

  int get unreadCount => _unreadCount;

  int get refreshIntervalMinutes {
    final raw = settings.get<Object?>('rss.refreshIntervalMinutes', 30);
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim()) ?? 30;
    return 30;
  }

  RssVaultConfig get currentConfig => RssVaultConfig(
    defaultTargetFolder: settings
        .getString('rss.defaultTargetFolder', fallback: 'Inbox/RSS')
        .trim(),
    digestFolder: settings
        .getString('rss.digestFolder', fallback: 'Inbox/RSS/Digest')
        .trim(),
  );

  /// Starts lifecycle listeners and schedules periodic/foreground refreshes.
  void start() {
    if (_disposed) return;
    controller.addListener(_onVaultChanged);
    settings.addListener(_onSettingsChanged);
    try {
      WidgetsBinding.instance.addObserver(this);
      _observerAttached = true;
    } catch (_) {
      // Headless unit tests without WidgetsBinding skip lifecycle observer.
    }
    _rebindVaultIfNeeded();
    _rescheduleTimer();
  }

  /// Returns an [RssService] bound to the current real vault, or `null` when
  /// viewing the built-in sample vault.
  RssService? serviceForCurrentVault() {
    _rebindVaultIfNeeded();
    return _service;
  }

  void updateUnreadCount(int count) {
    if (_disposed || _unreadCount == count) return;
    _unreadCount = count;
    notifyListeners();
    onStatusChanged?.call();
  }

  Future<void> refreshNow() async {
    if (_disposed) return;
    final svc = serviceForCurrentVault();
    if (svc == null) return;
    _lastAutoRefreshAt = DateTime.now().toUtc();
    try {
      await svc.refreshAll();
      await _recomputeUnread(svc);
    } catch (_) {
      // Network/parse errors are isolated inside RssService.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;
    if (state == AppLifecycleState.resumed &&
        (Platform.isAndroid || Platform.isIOS)) {
      _maybeRunForegroundStaleRefresh();
    }
  }

  void _maybeRunForegroundStaleRefresh() {
    final minutes = refreshIntervalMinutes;
    if (minutes <= 0) return;
    final last = _lastAutoRefreshAt;
    if (last == null ||
        DateTime.now().toUtc().difference(last) >= Duration(minutes: minutes)) {
      unawaited(refreshNow());
    }
  }

  void _onVaultChanged() {
    if (_disposed) return;
    _rebindVaultIfNeeded();
  }

  void _onSettingsChanged() {
    if (_disposed) return;
    // Rebind config if target/digest folders changed.
    if (_boundVaultPath.isNotEmpty) {
      _service?.dispose();
      _service = RssService(
        store: RssStore(vaultPath: _boundVaultPath),
        config: currentConfig,
      );
    }
    _rescheduleTimer();
  }

  void _rebindVaultIfNeeded() {
    final root = controller.snapshot.rootPath;
    final isSample = controller.snapshot.isSample;
    final desiredRoot = (!isSample && root.isNotEmpty) ? root : '';
    if (desiredRoot == _boundVaultPath &&
        (desiredRoot.isEmpty || _service != null)) {
      return;
    }

    _service?.dispose();
    _service = null;
    _boundVaultPath = desiredRoot;

    if (desiredRoot.isNotEmpty) {
      _service = RssService(
        store: RssStore(vaultPath: desiredRoot),
        config: currentConfig,
      );
      unawaited(_recomputeUnread(_service!));
    } else {
      updateUnreadCount(0);
    }
  }

  Future<void> _recomputeUnread(RssService svc) async {
    try {
      final feeds = await svc.store.loadFeeds();
      if (_disposed) return;
      final states = await svc.store.loadMergedItemStates();
      if (_disposed) return;
      var unread = 0;
      for (final feed in feeds) {
        final items = await svc.store.loadFeedItems(feed.id);
        for (final item in items) {
          final st = states[item.id];
          if (st == null || (!st.isRead && !st.isHidden)) {
            unread++;
          }
        }
      }
      updateUnreadCount(unread);
    } catch (_) {
      // Ignore transient disk errors during vault switch.
    }
  }

  void _rescheduleTimer() {
    _desktopTimer?.cancel();
    _desktopTimer = null;
    if (_disposed) return;
    // Do not spawn long-lived background timers inside headless flutter_test runs.
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    // Periodic background polling runs on desktop; mobile uses foreground stale-check.
    if (Platform.isAndroid || Platform.isIOS) return;
    final minutes = refreshIntervalMinutes;
    if (minutes <= 0) return;
    _desktopTimer = Timer.periodic(
      Duration(minutes: minutes),
      (_) => unawaited(refreshNow()),
    );
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _desktopTimer?.cancel();
    _desktopTimer = null;
    controller.removeListener(_onVaultChanged);
    settings.removeListener(_onSettingsChanged);
    if (_observerAttached) {
      try {
        WidgetsBinding.instance.removeObserver(this);
      } catch (_) {}
      _observerAttached = false;
    }
    _service?.dispose();
    _service = null;
    super.dispose();
  }
}

/// Toggleable built-in `rss-reader` [LocusModule] with full LIFO cleanup.
class RssReaderModule extends LocusModule {
  const RssReaderModule(this.controller, this.actions);

  final WorkspaceController controller;
  final ModuleShellActions actions;

  static const String moduleId = 'rss-reader';

  @override
  String get id => moduleId;

  @override
  ModuleLabelBuilder get nameBuilder =>
      (l10n) => l10n.rssTitle;

  @override
  IconData get icon => LucideIcons.rss;

  @override
  Future<void> enable(ModuleContext ctx) async {
    final runtime = RssModuleRuntime(
      controller: controller,
      settings: ctx.settings,
    );
    runtime.start();
    ctx.cleanups.add(runtime.dispose);

    ctx.registerSettings(
      SettingsSchema(
        moduleId: id,
        fields: <SettingField>[
          SettingField(
            key: 'rss.refreshIntervalMinutes',
            label: (l10n) => '${l10n.rssRefreshAll} (min)',
            kind: SettingKind.number,
            defaultValue: 30,
          ),
          SettingField(
            key: 'rss.defaultTargetFolder',
            label: (l10n) => l10n.rssTargetFolderHint,
            kind: SettingKind.text,
            defaultValue: 'Inbox/RSS',
          ),
          SettingField(
            key: 'rss.digestFolder',
            label: (l10n) => l10n.rssModeDigest,
            kind: SettingKind.text,
            defaultValue: 'Inbox/RSS/Digest',
          ),
          SettingField(
            key: 'rss.archiveImagesByDefault',
            label: (l10n) => l10n.rssDownloadImagesOpt,
            kind: SettingKind.toggle,
            defaultValue: false,
          ),
        ],
      ),
    );

    final open = actions.openRssReader;
    if (open != null) {
      ctx.registerRibbonAction(
        RibbonActionContribution(
          id: 'module.rss',
          moduleId: id,
          icon: LucideIcons.rss,
          tooltipBuilder: (l10n) => l10n.rssTitle,
          order: 10,
          onTap: open,
        ),
      );
      ctx.registerCommand(
        AppCommand(
          id: 'rss.open',
          labelBuilder: (l10n) => l10n.rssTitle,
          groupBuilder: (l10n) => l10n.rssTitle,
          callback: () async => open(),
        ),
      );
      ctx.registerStatusBarItem(
        StatusBarItemContribution(
          id: 'module.rss.unread',
          moduleId: id,
          order: 60,
          textBuilder: (l10n) =>
              runtime.unreadCount > 0 ? 'RSS · ${runtime.unreadCount}' : '',
          tooltipBuilder: (l10n) => l10n.rssTitle,
          onTap: open,
        ),
      );
    }

    ctx.registerCommand(
      AppCommand(
        id: 'rss.refreshAll',
        labelBuilder: (l10n) => l10n.rssRefreshAll,
        groupBuilder: (l10n) => l10n.rssTitle,
        callback: runtime.refreshNow,
      ),
    );

    ctx.registerViewType(
      ViewTypeContribution(
        kind: 'rss',
        moduleId: id,
        labelBuilder: (l10n) => l10n.rssTitle,
        icon: LucideIcons.rss,
        builder: (context, l10n, _) {
          final service = runtime.serviceForCurrentVault();
          if (service == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  l10n.settingsThemeVaultRequired,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTokens.inkMuted, fontSize: 13),
                ),
              ),
            );
          }
          return RssReaderView(
            key: ValueKey<String>('rss-${controller.rssOpenNonce}'),
            service: service,
            initialItemId: controller.rssInitialItemId,
            onOpenSavedNote: actions.openSavedRssNote,
            onQuoteToNote: actions.insertRssQuote,
            onUnreadCountChanged: runtime.updateUnreadCount,
          );
        },
      ),
    );

    final rssHost = HomeWidgetHost(
      controller: controller,
      openNote: (path, {newTab = false}) {
        final callback = actions.openHomeNote;
        if (callback != null) {
          callback(path, newTab: newTab);
        } else {
          unawaited(controller.openNoteByPath(path, openDrawer: true));
        }
      },
      openDailyNote: (date) {
        final callback = actions.openHomeDailyNote;
        if (callback != null) return callback(date);
        return controller.openOrCreateDailyNoteForDate(date);
      },
      openNewNote: () => unawaited(actions.newNoteDialog()),
      openVaultHealth: () {
        final callback = actions.openVaultHealthCenter;
        if (callback != null) {
          callback();
        } else {
          controller.openVaultHealthCenter();
        }
      },
      openActiveRecall: () {
        actions.openActiveRecall?.call();
      },
      openGraph: (path) => actions.openHomeGraph?.call(path),
      openRss: () {
        open?.call();
      },
    );
    ctx.registerHomeWidget(
      HomeWidgetContribution(
        id: 'rss_highlights',
        moduleId: id,
        icon: LucideIcons.rss,
        titleBuilder: (l10n) => l10n.homeRssTitle,
        descriptionBuilder: (l10n) => l10n.homeRssDesc,
        defaultSpan: 2,
        order: 35,
        builder: (context, l10n, config, onConfigChanged) =>
            RssHighlightsHomeWidget(host: rssHost, config: config),
        settingsBuilder: (context, l10n, config, onConfigChanged) {
          final raw = config['limit'];
          final limit = raw is num
              ? raw.toInt()
              : int.tryParse('${raw ?? ''}') ?? 5;
          return HomeNumberSetting(
            label: l10n.homeLimitSetting,
            value: limit,
            min: 3,
            max: 10,
            onChanged: (value) =>
                onConfigChanged(<String, dynamic>{...config, 'limit': value}),
          );
        },
      ),
    );
  }
}
