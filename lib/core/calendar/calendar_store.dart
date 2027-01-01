import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'calendar_models.dart';

/// Persisted external calendar subscription metadata (no credentials).
class CalendarSubscription {
  const CalendarSubscription({
    required this.id,
    required this.name,
    required this.url,
    this.enabled = true,
    this.etag,
    this.lastModified,
    this.lastFetchedAt,
    this.lastError,
  });

  final String id;
  final String name;
  final String url;
  final bool enabled;
  final String? etag;
  final String? lastModified;
  final DateTime? lastFetchedAt;
  final String? lastError;

  CalendarSubscription copyWith({
    String? name,
    String? url,
    bool? enabled,
    String? etag,
    bool clearEtag = false,
    String? lastModified,
    bool clearLastModified = false,
    DateTime? lastFetchedAt,
    String? lastError,
    bool clearLastError = false,
  }) {
    return CalendarSubscription(
      id: id,
      name: name ?? this.name,
      url: url ?? this.url,
      enabled: enabled ?? this.enabled,
      etag: clearEtag ? null : (etag ?? this.etag),
      lastModified: clearLastModified
          ? null
          : (lastModified ?? this.lastModified),
      lastFetchedAt: lastFetchedAt ?? this.lastFetchedAt,
      lastError: clearLastError ? null : (lastError ?? this.lastError),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'url': url,
    'enabled': enabled,
    if (etag != null) 'etag': etag,
    if (lastModified != null) 'lastModified': lastModified,
    if (lastFetchedAt != null)
      'lastFetchedAt': lastFetchedAt!.toIso8601String(),
    if (lastError != null) 'lastError': lastError,
  };

  factory CalendarSubscription.fromJson(Map<String, dynamic> json) {
    return CalendarSubscription(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      url: json['url']?.toString() ?? '',
      enabled: json['enabled'] != false,
      etag: json['etag']?.toString(),
      lastModified: json['lastModified']?.toString(),
      lastFetchedAt: DateTime.tryParse(json['lastFetchedAt']?.toString() ?? ''),
      lastError: json['lastError']?.toString(),
    );
  }
}

/// Local cache for external calendar subscriptions under `<vault>/.locus/calendar/`.
/// External events are never written as Markdown notes.
class CalendarStore {
  CalendarStore({required this.vaultPath});

  final String vaultPath;
  Future<void> _writeChain = Future<void>.value();

  String get rootDir => p.join(vaultPath, '.locus', 'calendar');
  String get subscriptionsPath => p.join(rootDir, 'subscriptions.json');
  String get exportsDir => p.join(rootDir, 'exports');

  String eventsFileFor(String subscriptionId) {
    final safe = subscriptionId.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return p.join(rootDir, 'events', '$safe.json');
  }

  Future<void> _mutate(Future<void> Function() fn) {
    final next = _writeChain.then((_) async {
      await fn();
    });
    _writeChain = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Future<List<CalendarSubscription>> loadSubscriptions() async {
    final file = File(subscriptionsPath);
    try {
      if (!await file.exists()) return const <CalendarSubscription>[];
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) {
        return const <CalendarSubscription>[];
      }
      final items = decoded['subscriptions'];
      if (items is! List<dynamic>) return const <CalendarSubscription>[];
      return items
          .whereType<Map<String, dynamic>>()
          .map(CalendarSubscription.fromJson)
          .where((item) => item.id.isNotEmpty && item.url.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const <CalendarSubscription>[];
    }
  }

  Future<void> saveSubscriptions(List<CalendarSubscription> subscriptions) {
    return _mutate(() async {
      await _writeJson(subscriptionsPath, <String, dynamic>{
        'version': 1,
        'subscriptions': subscriptions
            .map((item) => item.toJson())
            .toList(growable: false),
      });
    });
  }

  Future<void> saveEvents(String subscriptionId, List<CalendarEvent> events) {
    return _mutate(() async {
      await _writeJson(eventsFileFor(subscriptionId), <String, dynamic>{
        'version': 1,
        'subscriptionId': subscriptionId,
        'events': events.map((event) => event.toJson()).toList(growable: false),
      });
    });
  }

  Future<List<CalendarEvent>> loadEvents(String subscriptionId) async {
    final file = File(eventsFileFor(subscriptionId));
    try {
      if (!await file.exists()) return const <CalendarEvent>[];
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return const <CalendarEvent>[];
      final items = decoded['events'];
      if (items is! List<dynamic>) return const <CalendarEvent>[];
      return items
          .whereType<Map<String, dynamic>>()
          .map(CalendarEvent.fromJson)
          .toList(growable: false);
    } catch (_) {
      return const <CalendarEvent>[];
    }
  }

  Future<List<CalendarEvent>> loadAllCachedEvents() async {
    final events = <CalendarEvent>[];
    final dir = Directory(p.join(rootDir, 'events'));
    try {
      if (!await dir.exists()) return const <CalendarEvent>[];
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File || !entity.path.endsWith('.json')) continue;
        final decoded = jsonDecode(await entity.readAsString());
        if (decoded is! Map<String, dynamic>) continue;
        final rawEvents = decoded['events'];
        if (rawEvents is! List<dynamic>) continue;
        for (final raw in rawEvents.whereType<Map<String, dynamic>>()) {
          try {
            events.add(CalendarEvent.fromJson(raw));
          } catch (_) {
            // Skip one corrupt cached event without losing the whole cache.
          }
        }
      }
    } catch (_) {
      // Missing/corrupt cache is treated as an empty external calendar.
    }
    return events;
  }

  Future<String> writeExport(String icsContent) async {
    String two(int value) => value.toString().padLeft(2, '0');
    final now = DateTime.now();
    final stamp =
        '${now.year.toString().padLeft(4, '0')}${two(now.month)}${two(now.day)}-${two(now.hour)}${two(now.minute)}';
    final path = p.join(exportsDir, 'Locus-$stamp.ics');
    await _mutate(() async {
      await _writeAtomic(path, icsContent);
    });
    return path;
  }

  Future<void> deleteEvents(String subscriptionId) {
    return _mutate(() async {
      try {
        final file = File(eventsFileFor(subscriptionId));
        if (await file.exists()) await file.delete();
      } catch (_) {
        // Best-effort cache cleanup.
      }
    });
  }

  Future<void> _writeJson(String path, Map<String, dynamic> payload) async {
    const encoder = JsonEncoder.withIndent('  ');
    await _writeAtomic(path, '${encoder.convert(payload)}\n');
  }

  Future<void> _writeAtomic(String path, String content) async {
    try {
      final target = File(path);
      await target.parent.create(recursive: true);
      final tmp = File('$path.tmp-${DateTime.now().microsecondsSinceEpoch}');
      await tmp.writeAsString(content, flush: true);
      if (await target.exists()) {
        await target.delete();
      }
      await tmp.rename(target.path);
    } catch (_) {
      // Ignore write failures in read-only/sandboxed vaults.
    }
  }
}
