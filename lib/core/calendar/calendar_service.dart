import 'dart:convert';

import 'package:http/http.dart' as http;

import 'calendar_ics.dart';
import 'calendar_models.dart';
import 'calendar_store.dart';

class CalendarRefreshResult {
  const CalendarRefreshResult({
    required this.subscriptionId,
    this.eventCount = 0,
    this.notModified = false,
    this.error,
  });

  final String subscriptionId;
  final int eventCount;
  final bool notModified;
  final String? error;
  bool get isOk => error == null;
}

/// Fetches read-only `.ics` subscriptions into the local calendar cache.
/// No OAuth, accounts or server-side service is involved.
class CalendarService {
  CalendarService({
    required this.store,
    http.Client? httpClient,
    DateTime Function()? clock,
  }) : _http = httpClient ?? http.Client(),
       _ownsClient = httpClient == null,
       _clock = clock ?? _defaultUtcNow;

  final CalendarStore store;
  final http.Client _http;
  final bool _ownsClient;
  final DateTime Function() _clock;

  static const String _userAgent =
      'Locus-Calendar/0.19 (+https://github.com/r0madeus/locus)';

  static DateTime _defaultUtcNow() => DateTime.now().toUtc();

  void dispose() {
    if (_ownsClient) _http.close();
  }

  Future<CalendarSubscription> addSubscription({
    required String name,
    required String url,
  }) async {
    final trimmedUrl = url.trim();
    final uri = Uri.tryParse(trimmedUrl);
    if (uri == null ||
        !(uri.scheme == 'https' || uri.scheme == 'http') ||
        uri.host.isEmpty) {
      throw ArgumentError('Calendar URL must start with http:// or https://');
    }
    final cleanName = name.trim().isEmpty ? uri.host : name.trim();
    final id = IcsCodec.subscriptionIdForUrl(trimmedUrl);
    final subscriptions = List<CalendarSubscription>.from(
      await store.loadSubscriptions(),
    );
    final existingIndex = subscriptions.indexWhere(
      (item) => item.id == id || item.url == trimmedUrl,
    );
    final subscription = CalendarSubscription(
      id: existingIndex >= 0 ? subscriptions[existingIndex].id : id,
      name: cleanName,
      url: trimmedUrl,
    );
    if (existingIndex >= 0) {
      subscriptions[existingIndex] = subscription;
    } else {
      subscriptions.add(subscription);
    }
    await store.saveSubscriptions(subscriptions);
    return subscription;
  }

  Future<void> removeSubscription(String subscriptionId) async {
    final subscriptions = (await store.loadSubscriptions())
        .where((item) => item.id != subscriptionId)
        .toList(growable: false);
    await store.saveSubscriptions(subscriptions);
    await store.deleteEvents(subscriptionId);
  }

  Future<CalendarRefreshResult> refreshSubscription(
    String subscriptionId,
  ) async {
    final subscriptions = List<CalendarSubscription>.from(
      await store.loadSubscriptions(),
    );
    final index = subscriptions.indexWhere((item) => item.id == subscriptionId);
    if (index < 0) {
      return CalendarRefreshResult(
        subscriptionId: subscriptionId,
        error: 'Calendar subscription not found',
      );
    }
    final subscription = subscriptions[index];
    try {
      final headers = <String, String>{'User-Agent': _userAgent};
      final etag = subscription.etag;
      if (etag != null && etag.isNotEmpty) headers['If-None-Match'] = etag;
      final modified = subscription.lastModified;
      if (modified != null && modified.isNotEmpty) {
        headers['If-Modified-Since'] = modified;
      }
      final response = await _http
          .get(Uri.parse(subscription.url), headers: headers)
          .timeout(const Duration(seconds: 25));
      final now = _clock();
      if (response.statusCode == 304) {
        subscriptions[index] = subscription.copyWith(
          lastFetchedAt: now,
          clearLastError: true,
        );
        await store.saveSubscriptions(subscriptions);
        return CalendarRefreshResult(
          subscriptionId: subscriptionId,
          notModified: true,
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = 'HTTP ${response.statusCode}';
        subscriptions[index] = subscription.copyWith(
          lastFetchedAt: now,
          lastError: message,
        );
        await store.saveSubscriptions(subscriptions);
        return CalendarRefreshResult(
          subscriptionId: subscriptionId,
          error: message,
        );
      }
      final body = utf8.decode(response.bodyBytes, allowMalformed: true);
      final events = IcsCodec.parse(
        body,
        subscriptionId: subscription.id,
        calendarName: subscription.name,
      );
      await store.saveEvents(subscription.id, events);
      final headersLower = <String, String>{
        for (final entry in response.headers.entries)
          entry.key.toLowerCase(): entry.value,
      };
      subscriptions[index] = subscription.copyWith(
        etag: headersLower['etag'],
        clearEtag: headersLower['etag'] == null,
        lastModified: headersLower['last-modified'],
        clearLastModified: headersLower['last-modified'] == null,
        lastFetchedAt: now,
        clearLastError: true,
      );
      await store.saveSubscriptions(subscriptions);
      return CalendarRefreshResult(
        subscriptionId: subscriptionId,
        eventCount: events.length,
      );
    } catch (error) {
      subscriptions[index] = subscription.copyWith(
        lastFetchedAt: _clock(),
        lastError: error.toString(),
      );
      await store.saveSubscriptions(subscriptions);
      return CalendarRefreshResult(
        subscriptionId: subscriptionId,
        error: error.toString(),
      );
    }
  }

  Future<List<CalendarRefreshResult>> refreshAll() async {
    final subscriptions = (await store.loadSubscriptions())
        .where((item) => item.enabled)
        .toList(growable: false);
    final results = <CalendarRefreshResult>[];
    for (final subscription in subscriptions) {
      results.add(await refreshSubscription(subscription.id));
    }
    return results;
  }

  Future<String> exportIcs(List<CalendarEvent> localEvents) async {
    return IcsCodec.build(localEvents, calendarName: 'Locus', now: _clock);
  }
}
