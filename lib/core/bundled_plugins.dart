import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../core/bridge/generated/api/plugin_api.dart' as plugin_bridge;
import '../state/workspace_controller.dart';

/// Metadata for an official QuickJS API v2 plugin bundled with Locus.
class BundledPluginMeta {
  const BundledPluginMeta({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.version,
    this.experimental = false,
  });

  final String id;
  final String name;
  final String description;
  final String category;
  final String version;
  final bool experimental;
}

/// Catalog and 1-click installer for official bundled QuickJS API v2 plugins.
abstract final class BundledPlugins {
  static const List<BundledPluginMeta> catalog = <BundledPluginMeta>[
    BundledPluginMeta(
      id: 'law-linker',
      name: 'Kanun & İçtihat Bağlayıcı',
      description:
          'TBK/TMK/TCK/HMK ve Yargıtay/Danıştay/AYM atıflarını tespit eder; Ctrl+Shift+L ile [[wikilink]] yapar.',
      category: 'Hukuk',
      version: '1.0.0',
    ),
    BundledPluginMeta(
      id: 'smart-cards',
      name: 'Akıllı Kod Bloğu Kartları',
      description:
          '```olay, ```dava ve ```ozet bloklarını okuma modunda düzenli kart ve tablolara çevirir.',
      category: 'Not',
      version: '1.0.0',
    ),
    BundledPluginMeta(
      id: 'flashcards-srs',
      name: 'Not İçi Flashcard (SRS)',
      description:
          'Notlardaki "soru:: cevap" satırlarını SM-2 aralıklı tekrar ile sağ panelde çalıştırır.',
      category: 'Öğrenme',
      version: '1.1.0',
    ),
    BundledPluginMeta(
      id: 'calibre-bridge',
      name: 'Yerel Calibre Köprüsü',
      description:
          'Yerel Calibre Content Server (127.0.0.1:8080) üzerinde kitap arar ve künye ekler.',
      category: 'Araştırma',
      version: '1.0.0',
    ),
    BundledPluginMeta(
      id: 'vault-hygiene',
      name: 'Kasa Sağlığı & Kırık Link Avcısı',
      description:
          'Kırık [[wikilink]] ve yetim notları durum çubuğunda ve sağ panelde raporlar.',
      category: 'Kasa',
      version: '1.0.0',
    ),
    BundledPluginMeta(
      id: 'focus-meter',
      name: 'Odak & Kelime Ölçer',
      description:
          'Aktif not kelime sayısı, okuma süresi ve bugün dokunulan notları durum çubuğunda gösterir.',
      category: 'Odak',
      version: '1.0.0',
    ),
    BundledPluginMeta(
      id: 'quick-templates',
      name: 'Hızlı Şablonlar',
      description:
          'Hukuk Ders Notu, Olay Kartı ve Tarihli Kayıt şablonlarını kısayolla imlece ekler.',
      category: 'Üretkenlik',
      version: '1.0.0',
    ),
  ];

  static BundledPluginMeta? catalogEntry(String id) {
    for (final item in catalog) {
      if (item.id == id) return item;
    }
    return null;
  }

  /// Returns true when the bundled catalog ships a newer version than the
  /// installed plugin's manifest version.
  static bool hasUpdate(String pluginId, String installedVersion) {
    final bundled = catalogEntry(pluginId);
    if (bundled == null) return false;
    return compareVersions(bundled.version, installedVersion) > 0;
  }

  /// Compares dotted numeric versions (e.g. 1.2.0 vs 1.10.0). Non-numeric
  /// suffixes are ignored so local dev builds never look newer by accident.
  static int compareVersions(String a, String b) {
    List<int> parts(String value) {
      final core = value.split('-').first.split('+').first;
      return core
          .split('.')
          .map((part) => int.tryParse(part.trim()) ?? 0)
          .toList(growable: false);
    }

    final left = parts(a);
    final right = parts(b);
    final length = left.length > right.length ? left.length : right.length;
    for (var i = 0; i < length; i++) {
      final l = i < left.length ? left[i] : 0;
      final r = i < right.length ? right[i] : 0;
      if (l != r) return l.compareTo(r);
    }
    return 0;
  }

  /// Extracts a bundled plugin's assets and installs it into the active vault
  /// through the standard Rust manifest validator and permission boundary.
  static Future<plugin_bridge.PluginInfo?> installToVault(
    String pluginId,
    WorkspaceController controller,
  ) async {
    final manifest = await rootBundle.loadString(
      'assets/plugins/$pluginId/locus-plugin.json',
    );
    final script = await rootBundle.loadString(
      'assets/plugins/$pluginId/main.js',
    );
    final stage = Directory.systemTemp.createTempSync('locus_bundled_');
    try {
      final pluginDir = Directory(p.join(stage.path, pluginId))
        ..createSync(recursive: true);
      File(p.join(pluginDir.path, 'locus-plugin.json'))
          .writeAsStringSync(manifest);
      File(p.join(pluginDir.path, 'main.js')).writeAsStringSync(script);
      return await controller.pluginInstallFromDir(pluginDir.path);
    } finally {
      try {
        stage.deleteSync(recursive: true);
      } catch (_) {}
    }
  }
}
