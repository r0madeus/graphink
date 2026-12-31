import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// One day of local activity metadata (K26 `.locus/insights/<device>.jsonl`).
///
/// Only anonymous counters are stored: no note text, titles, queries, URLs,
/// keystrokes, IPs or real device names.
class InsightsDay {
  InsightsDay({
    required this.dateKey,
    List<int>? hourly,
    this.created = 0,
    this.edited = 0,
    this.opened = 0,
    this.wordsAdded = 0,
    this.wordsDeleted = 0,
    this.links = 0,
    this.tasksDone = 0,
    this.focusMinutes = 0,
    Map<String, int>? relations,
    Map<String, int>? modules,
  }) : hourly = List<int>.generate(
         24,
         (i) => hourly != null && i < hourly.length ? hourly[i] : 0,
       ),
       relations = relations == null
           ? <String, int>{}
           : Map<String, int>.of(relations),
       modules = modules == null
           ? <String, int>{}
           : Map<String, int>.of(modules);

  final String dateKey;
  final List<int> hourly;
  int created;
  int edited;
  int opened;
  int wordsAdded;
  int wordsDeleted;
  int links;
  int tasksDone;
  int focusMinutes;
  final Map<String, int> relations;
  final Map<String, int> modules;

  /// Activity units used to shade the contribution heatmap. Opening alone
  /// does not count as writing activity.
  int get activityUnits =>
      created + edited + links + tasksDone + (wordsAdded > 0 ? 1 : 0);

  int get totalWords => wordsAdded > 0 ? wordsAdded : 0;

  InsightsDay copy() {
    return InsightsDay(
      dateKey: dateKey,
      hourly: List<int>.of(hourly),
      created: created,
      edited: edited,
      opened: opened,
      wordsAdded: wordsAdded,
      wordsDeleted: wordsDeleted,
      links: links,
      tasksDone: tasksDone,
      focusMinutes: focusMinutes,
      relations: relations,
      modules: modules,
    );
  }

  void addDelta({
    int created = 0,
    int edited = 0,
    int opened = 0,
    int wordsAdded = 0,
    int wordsDeleted = 0,
    int links = 0,
    int tasksDone = 0,
    int focusMinutes = 0,
    String? relationType,
    String? moduleKey,
    int moduleDelta = 0,
    DateTime? at,
  }) {
    this.created += created;
    this.edited += edited;
    this.opened += opened;
    this.wordsAdded += wordsAdded;
    this.wordsDeleted += wordsDeleted;
    this.links += links;
    this.tasksDone += tasksDone;
    this.focusMinutes += focusMinutes;
    if (relationType != null && relationType.trim().isNotEmpty) {
      final key = relationType.trim();
      relations[key] = (relations[key] ?? 0) + 1;
    }
    if (moduleKey != null && moduleKey.trim().isNotEmpty && moduleDelta != 0) {
      final key = moduleKey.trim();
      modules[key] = (modules[key] ?? 0) + moduleDelta;
    }
    if (at != null) {
      final hour = at.hour.clamp(0, 23);
      final weight =
          created +
          edited +
          links +
          tasksDone +
          (wordsAdded > 0 ? 1 : 0) +
          (opened > 0 ? 1 : 0);
      hourly[hour] += weight <= 0 ? 1 : weight;
    }
  }

  void mergeFrom(InsightsDay other) {
    created += other.created;
    edited += other.edited;
    opened += other.opened;
    wordsAdded += other.wordsAdded;
    wordsDeleted += other.wordsDeleted;
    links += other.links;
    tasksDone += other.tasksDone;
    focusMinutes += other.focusMinutes;
    for (var i = 0; i < 24; i++) {
      hourly[i] += other.hourly[i];
    }
    other.relations.forEach((key, value) {
      relations[key] = (relations[key] ?? 0) + value;
    });
    other.modules.forEach((key, value) {
      modules[key] = (modules[key] ?? 0) + value;
    });
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'd': dateKey,
    'h': hourly,
    if (created != 0) 'cr': created,
    if (edited != 0) 'ed': edited,
    if (opened != 0) 'op': opened,
    if (wordsAdded != 0) 'wa': wordsAdded,
    if (wordsDeleted != 0) 'wd': wordsDeleted,
    if (links != 0) 'lk': links,
    if (relations.isNotEmpty) 'rel': relations,
    if (tasksDone != 0) 'tk': tasksDone,
    if (focusMinutes != 0) 'fm': focusMinutes,
    if (modules.isNotEmpty) 'mod': modules,
  };

  factory InsightsDay.fromJson(Map<String, dynamic> json) {
    int readInt(String key) {
      final raw = json[key];
      if (raw is num) return raw.toInt();
      return int.tryParse(raw?.toString() ?? '') ?? 0;
    }

    Map<String, int> readMap(String key) {
      final raw = json[key];
      if (raw is! Map) return <String, int>{};
      final out = <String, int>{};
      raw.forEach((k, v) {
        final value = v is num ? v.toInt() : int.tryParse('$v') ?? 0;
        if (value != 0) out[k.toString()] = value;
      });
      return out;
    }

    final rawHourly = json['h'];
    final hourly = List<int>.generate(24, (i) {
      if (rawHourly is! List || i >= rawHourly.length) return 0;
      final raw = rawHourly[i];
      return raw is num ? raw.toInt() : int.tryParse('$raw') ?? 0;
    });
    return InsightsDay(
      dateKey: (json['d']?.toString() ?? '').trim(),
      hourly: hourly,
      created: readInt('cr'),
      edited: readInt('ed'),
      opened: readInt('op'),
      wordsAdded: readInt('wa'),
      wordsDeleted: readInt('wd'),
      links: readInt('lk'),
      tasksDone: readInt('tk'),
      focusMinutes: readInt('fm'),
      relations: readMap('rel'),
      modules: readMap('mod'),
    );
  }
}

/// Local, zero-telemetry activity store.
///
/// Each device owns one `.locus/insights/<deviceId>.jsonl` file (one summary
/// line per day). Reads merge all synced device files by summing counters.
class InsightsStore extends ChangeNotifier {
  InsightsStore({
    required this.vaultRoot,
    required this.deviceId,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _ensureToday();
  }

  final String vaultRoot;
  final String deviceId;
  final DateTime Function() _clock;

  final Map<String, InsightsDay> _ownDays = <String, InsightsDay>{};
  final Map<String, InsightsDay> _mergedDays = <String, InsightsDay>{};
  Timer? _flushTimer;
  bool _disposed = false;
  bool _loaded = false;

  bool get isPersistent => vaultRoot.trim().isNotEmpty;

  Map<String, InsightsDay> get days =>
      Map<String, InsightsDay>.unmodifiable(_mergedDays);

  DateTime get today => dateOnly(_clock());

  static DateTime dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  static String dateKey(DateTime date) {
    final normalized = dateOnly(date);
    final y = normalized.year.toString().padLeft(4, '0');
    final m = normalized.month.toString().padLeft(2, '0');
    final d = normalized.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime? parseDateKey(String key) {
    final parts = key.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    final date = DateTime(y, m, d);
    if (date.year != y || date.month != m || date.day != d) return null;
    return date;
  }

  String get _dirPath => p.join(vaultRoot, '.locus', 'insights');

  String get _ownFilePath => p.join(_dirPath, '$deviceId.jsonl');

  /// Loads and merges all device `.jsonl` files in the vault.
  Future<void> load() async {
    _mergedDays.clear();
    _ownDays.clear();
    if (!isPersistent) {
      _ensureToday();
      _loaded = true;
      if (!_disposed) notifyListeners();
      return;
    }
    try {
      final dir = Directory(_dirPath);
      if (await dir.exists()) {
        await for (final entity in dir.list(followLinks: false)) {
          if (entity is! File || !entity.path.endsWith('.jsonl')) continue;
          final perDevice = <String, InsightsDay>{};
          try {
            final lines = await entity.readAsLines();
            for (final rawLine in lines) {
              final line = rawLine.trim();
              if (line.isEmpty) continue;
              try {
                final decoded = jsonDecode(line);
                if (decoded is! Map<String, dynamic>) continue;
                final day = InsightsDay.fromJson(decoded);
                if (day.dateKey.isEmpty) continue;
                if (parseDateKey(day.dateKey) == null) continue;
                // Later lines for the same date supersede earlier ones.
                perDevice[day.dateKey] = day;
              } catch (_) {
                // Skip corrupt line without discarding other days.
              }
            }
          } catch (_) {
            continue;
          }
          final isOwn = p.basename(entity.path) == '$deviceId.jsonl';
          if (isOwn) {
            for (final entry in perDevice.entries) {
              _ownDays[entry.key] = entry.value;
            }
          }
          for (final entry in perDevice.entries) {
            final existing = _mergedDays[entry.key];
            if (existing == null) {
              _mergedDays[entry.key] = entry.value.copy();
            } else {
              existing.mergeFrom(entry.value);
            }
          }
        }
      }
    } catch (_) {
      // Corrupt or unreadable insights directory falls back to empty stats.
    }
    _ensureToday();
    _loaded = true;
    if (!_disposed) notifyListeners();
  }

  bool get loaded => _loaded;

  void _ensureToday() {
    final key = dateKey(today);
    _ownDays.putIfAbsent(key, () => InsightsDay(dateKey: key));
    _mergedDays.putIfAbsent(key, () => InsightsDay(dateKey: key));
  }

  InsightsDay? forDate(DateTime date) => _mergedDays[dateKey(date)];

  InsightsDay get todayData => _mergedDays[dateKey(today)]!;

  int get currentStreak {
    var cursor = today;
    final todayData = _mergedDays[dateKey(cursor)];
    if (todayData == null || todayData.activityUnits <= 0) {
      // A streak that is still alive from yesterday is shown until midnight.
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var streak = 0;
    while (true) {
      final data = _mergedDays[dateKey(cursor)];
      if (data == null || data.activityUnits <= 0) break;
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  int get activeDays =>
      _mergedDays.values.where((day) => day.activityUnits > 0).length;

  int get longestStreak {
    final active =
        _mergedDays.values
            .where((day) => day.activityUnits > 0)
            .map((day) => parseDateKey(day.dateKey))
            .whereType<DateTime>()
            .toList()
          ..sort();
    if (active.isEmpty) return 0;
    var best = 1;
    var current = 1;
    for (var i = 1; i < active.length; i++) {
      final diff = active[i].difference(active[i - 1]).inDays;
      if (diff == 1) {
        current++;
        if (current > best) best = current;
      } else if (diff > 1) {
        current = 1;
      }
    }
    return best;
  }

  /// Today's unit count, or this week's (Monday..today) when requested.
  int unitsSince(DateTime from, {DateTime? to}) {
    final end = dateOnly(to ?? today);
    var cursor = dateOnly(from);
    var total = 0;
    while (!cursor.isAfter(end)) {
      total += _mergedDays[dateKey(cursor)]?.activityUnits ?? 0;
      cursor = cursor.add(const Duration(days: 1));
    }
    return total;
  }

  int get thisWeekUnits {
    final now = today;
    final monday = now.subtract(Duration(days: now.weekday - 1));
    return unitsSince(monday, to: now);
  }

  /// Records an activity delta on the current day's summary line.
  Future<void> record({
    int created = 0,
    int edited = 0,
    int opened = 0,
    int wordsAdded = 0,
    int wordsDeleted = 0,
    int links = 0,
    int tasksDone = 0,
    int focusMinutes = 0,
    String? relationType,
    String? moduleKey,
    int moduleDelta = 0,
    DateTime? at,
    bool notify = true,
  }) async {
    if (_disposed) return;
    final when = at ?? _clock();
    final key = dateKey(when);
    final own = _ownDays.putIfAbsent(key, () => InsightsDay(dateKey: key));
    final merged = _mergedDays.putIfAbsent(
      key,
      () => InsightsDay(dateKey: key),
    );
    final delta = InsightsDay(dateKey: key)
      ..addDelta(
        created: created,
        edited: edited,
        opened: opened,
        wordsAdded: wordsAdded,
        wordsDeleted: wordsDeleted,
        links: links,
        tasksDone: tasksDone,
        focusMinutes: focusMinutes,
        relationType: relationType,
        moduleKey: moduleKey,
        moduleDelta: moduleDelta,
        at: when,
      );
    own.mergeFrom(delta);
    merged.mergeFrom(delta);
    if (notify) notifyListeners();
    _scheduleFlush();
  }

  void _scheduleFlush() {
    if (!isPersistent || _disposed) return;
    _flushTimer?.cancel();
    _flushTimer = Timer(const Duration(milliseconds: 1200), () {
      unawaited(flush());
    });
  }

  /// Writes this device's daily summary lines atomically (one line per day).
  Future<void> flush() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (!isPersistent || _disposed) return;
    try {
      // A renamed/moved/deleted vault must not be recreated just to flush
      // its old insights sidecar.
      if (!await Directory(vaultRoot).exists()) return;
      final dir = Directory(_dirPath);
      await dir.create(recursive: true);
      final keys = _ownDays.keys.toList()..sort();
      final buffer = StringBuffer();
      for (final key in keys) {
        final day = _ownDays[key]!;
        buffer.writeln(jsonEncode(day.toJson()));
      }
      final target = File(_ownFilePath);
      final tmp = File(
        '${target.path}.tmp-${DateTime.now().microsecondsSinceEpoch}',
      );
      await tmp.writeAsString(buffer.toString(), flush: true);
      if (Platform.isWindows && await target.exists()) {
        final backup = File('${target.path}.bak');
        if (await backup.exists()) await backup.delete();
        await target.rename(backup.path);
        try {
          await tmp.rename(target.path);
        } catch (_) {
          if (await backup.exists()) await backup.rename(target.path);
          rethrow;
        }
        if (await backup.exists()) await backup.delete();
      } else {
        await tmp.rename(target.path);
      }
    } catch (_) {
      // Read-only / sandboxed vaults simply skip insights persistence.
    }
  }

  Map<String, dynamic> exportJson() => <String, dynamic>{
    'version': 1,
    'deviceId': deviceId,
    'days': _ownDays.values.map((day) => day.toJson()).toList(growable: false)
      ..sort((a, b) => '${a['d']}'.compareTo('${b['d']}')),
  };

  Future<void> reset() async {
    _ownDays.clear();
    _mergedDays.clear();
    _ensureToday();
    if (isPersistent) {
      try {
        final file = File(_ownFilePath);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _flushTimer?.cancel();
    _flushTimer = null;
    super.dispose();
  }
}
