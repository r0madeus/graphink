import 'dart:convert';

/// One widget placed on the customizable Home dashboard.
class HomeWidgetConfig {
  HomeWidgetConfig({
    required this.id,
    required this.type,
    this.span = 1,
    Map<String, dynamic>? config,
    this.hidden = false,
  }) : config = config ?? <String, dynamic>{};

  final String id;
  String type;
  int span;
  Map<String, dynamic> config;
  bool hidden;

  HomeWidgetConfig copyWith({
    String? id,
    String? type,
    int? span,
    Map<String, dynamic>? config,
    bool? hidden,
  }) {
    return HomeWidgetConfig(
      id: id ?? this.id,
      type: type ?? this.type,
      span: (span ?? this.span).clamp(1, HomeLayout.maxColumns),
      config: config == null
          ? Map<String, dynamic>.of(this.config)
          : Map<String, dynamic>.of(config),
      hidden: hidden ?? this.hidden,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'type': type,
    'span': span.clamp(1, HomeLayout.maxColumns),
    'config': config,
    if (hidden) 'hidden': true,
  };

  factory HomeWidgetConfig.fromJson(Map<String, dynamic> json) {
    final rawId = json['id']?.toString().trim() ?? '';
    final rawType = json['type']?.toString().trim() ?? '';
    final rawSpan = json['span'];
    final span = rawSpan is num
        ? rawSpan.toInt()
        : int.tryParse(rawSpan?.toString() ?? '') ?? 1;
    final rawConfig = json['config'];
    return HomeWidgetConfig(
      id: rawId.isEmpty ? 'w_$rawType' : rawId,
      type: rawType.isEmpty ? 'unknown' : rawType,
      span: span.clamp(1, HomeLayout.maxColumns),
      config: rawConfig is Map
          ? <String, dynamic>{
              for (final entry in rawConfig.entries)
                entry.key.toString(): entry.value,
            }
          : <String, dynamic>{},
      hidden: json['hidden'] == true,
    );
  }
}

/// Persisted `.locus/home.json` layout: widget order, spans and configs.
class HomeLayout {
  HomeLayout({
    this.version = 1,
    this.columns = 3,
    List<HomeWidgetConfig>? widgets,
  }) : widgets = widgets ?? <HomeWidgetConfig>[];

  static const int maxColumns = 3;

  int version;
  int columns;
  List<HomeWidgetConfig> widgets;

  static HomeLayout defaultLayout() {
    return HomeLayout(
      columns: 3,
      widgets: <HomeWidgetConfig>[
        HomeWidgetConfig(
          id: 'w_heatmap',
          type: 'heatmap',
          span: 2,
          config: <String, dynamic>{'weeks': 26},
        ),
        HomeWidgetConfig(id: 'w_calendar', type: 'calendar', span: 1),
        HomeWidgetConfig(
          id: 'w_rss',
          type: 'rss_highlights',
          span: 2,
          config: <String, dynamic>{'limit': 5},
        ),
        HomeWidgetConfig(
          id: 'w_recent',
          type: 'recent_bookmarks',
          span: 1,
          config: <String, dynamic>{'limit': 6},
        ),
        HomeWidgetConfig(
          id: 'w_capture',
          type: 'quick_capture',
          span: 3,
          config: <String, dynamic>{'target': 'inbox'},
        ),
      ],
    );
  }

  HomeLayout copy() {
    return HomeLayout(
      version: version,
      columns: columns,
      widgets: widgets.map((w) => w.copyWith()).toList(growable: true),
    );
  }

  HomeWidgetConfig? widgetById(String id) {
    for (final widget in widgets) {
      if (widget.id == id) return widget;
    }
    return null;
  }

  String nextWidgetId(String type) {
    final base = 'w_${type}_${widgets.length + 1}';
    var candidate = base;
    var counter = 2;
    while (widgets.any((w) => w.id == candidate)) {
      candidate = '${base}_$counter';
      counter++;
    }
    return candidate;
  }

  HomeWidgetConfig addWidget(
    String type, {
    int span = 1,
    Map<String, dynamic>? config,
  }) {
    final widget = HomeWidgetConfig(
      id: nextWidgetId(type),
      type: type,
      span: span.clamp(1, columns.clamp(1, maxColumns)),
      config: config,
    );
    widgets.add(widget);
    return widget;
  }

  bool removeWidget(String id) {
    final before = widgets.length;
    widgets.removeWhere((w) => w.id == id);
    return widgets.length != before;
  }

  bool updateWidget(
    String id, {
    int? span,
    Map<String, dynamic>? config,
    bool? hidden,
  }) {
    final index = widgets.indexWhere((w) => w.id == id);
    if (index == -1) return false;
    widgets[index] = widgets[index].copyWith(
      span: span,
      config: config,
      hidden: hidden,
    );
    return true;
  }

  /// Moves the widget at [oldIndex] to [newIndex] in the final order.
  bool moveWidget(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= widgets.length) return false;
    final target = newIndex.clamp(0, widgets.length - 1);
    if (target == oldIndex) return false;
    final item = widgets.removeAt(oldIndex);
    widgets.insert(target, item);
    return true;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'version': version,
    'columns': columns.clamp(1, maxColumns),
    'widgets': widgets.map((w) => w.toJson()).toList(growable: false),
  };

  String encode() => const JsonEncoder.withIndent('  ').convert(toJson());

  factory HomeLayout.fromJson(Map<String, dynamic> json) {
    final rawColumns = json['columns'];
    final columns = rawColumns is num
        ? rawColumns.toInt().clamp(1, maxColumns)
        : int.tryParse(rawColumns?.toString() ?? '')?.clamp(1, maxColumns) ?? 3;
    final rawWidgets = json['widgets'];
    final widgets = <HomeWidgetConfig>[];
    if (rawWidgets is List) {
      final seen = <String>{};
      for (final raw in rawWidgets) {
        if (raw is! Map) continue;
        final widget = HomeWidgetConfig.fromJson(
          Map<String, dynamic>.from(raw),
        );
        if (widget.type == 'unknown' || widget.type.isEmpty) continue;
        if (!seen.add(widget.id)) continue;
        widgets.add(widget);
      }
    }
    return HomeLayout(version: 1, columns: columns, widgets: widgets);
  }

  static HomeLayout decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return defaultLayout();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return HomeLayout.fromJson(decoded);
      }
    } catch (_) {
      // Corrupt home.json falls back cleanly to the default dashboard.
    }
    return defaultLayout();
  }
}
