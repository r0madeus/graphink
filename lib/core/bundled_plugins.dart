import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../core/bridge/generated/api/plugin_api.dart' as plugin_bridge;
import '../state/workspace_controller.dart';

/// Metadata for an official QuickJS API v2 plugin bundled with Graphink.
class BundledPluginMeta {
  const BundledPluginMeta({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
  });

  final String id;
  final String name;
  final String description;
  final String category;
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
    ),
    BundledPluginMeta(
      id: 'smart-cards',
      name: 'Akıllı Kod Bloğu Kartları',
      description:
          '```olay, ```dava ve ```ozet bloklarını okuma modunda düzenli kart ve tablolara çevirir.',
      category: 'Not',
    ),
    BundledPluginMeta(
      id: 'flashcards-srs',
      name: 'Not İçi Flashcard (SRS)',
      description:
          'Notlardaki "soru:: cevap" satırlarını SM-2 aralıklı tekrar ile sağ panelde çalıştırır.',
      category: 'Öğrenme',
    ),
    BundledPluginMeta(
      id: 'calibre-bridge',
      name: 'Yerel Calibre Köprüsü',
      description:
          'Yerel Calibre Content Server (127.0.0.1:8080) üzerinde kitap arar ve künye ekler.',
      category: 'Araştırma',
    ),
    BundledPluginMeta(
      id: 'vault-hygiene',
      name: 'Kasa Sağlığı & Kırık Link Avcısı',
      description:
          'Kırık [[wikilink]] ve yetim notları durum çubuğunda ve sağ panelde raporlar.',
      category: 'Kasa',
    ),
    BundledPluginMeta(
      id: 'focus-meter',
      name: 'Odak & Kelime Ölçer',
      description:
          'Aktif not kelime sayısı, okuma süresi ve bugün dokunulan notları durum çubuğunda gösterir.',
      category: 'Odak',
    ),
    BundledPluginMeta(
      id: 'quick-templates',
      name: 'Hızlı Şablonlar',
      description:
          'Hukuk Ders Notu, Olay Kartı ve Tarihli Kayıt şablonlarını kısayolla imlece ekler.',
      category: 'Üretkenlik',
    ),
  ];

  /// Extracts a bundled plugin's assets and installs it into the active vault
  /// through the standard Rust manifest validator and permission boundary.
  static Future<plugin_bridge.PluginInfo?> installToVault(
    String pluginId,
    WorkspaceController controller,
  ) async {
    final manifest = await rootBundle.loadString(
      'assets/plugins/$pluginId/graphink-plugin.json',
    );
    final script = await rootBundle.loadString(
      'assets/plugins/$pluginId/main.js',
    );
    final stage = Directory.systemTemp.createTempSync('graphink_bundled_');
    try {
      final pluginDir = Directory(p.join(stage.path, pluginId))
        ..createSync(recursive: true);
      File(p.join(pluginDir.path, 'graphink-plugin.json'))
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
