// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Turkish (`tr`).
class AppLocalizationsTr extends AppLocalizations {
  AppLocalizationsTr([String locale = 'tr']) : super(locale);

  @override
  String get appTitle => 'Locus';

  @override
  String get menuTooltip => 'Klasör ve ayarlar';

  @override
  String get openFolder => 'Klasör aç…';

  @override
  String get reloadFolder => 'Yenile';

  @override
  String get loadDemoNotes => 'Örnek notlar';

  @override
  String get checkForUpdates => 'Güncellemeleri kontrol et';

  @override
  String updateAvailableTag(String tag) {
    return 'Güncelleme ($tag)';
  }

  @override
  String get language => 'Dil';

  @override
  String get languageSystem => 'Sistem dili';

  @override
  String get languageTurkish => 'Türkçe';

  @override
  String get languageEnglish => 'English';

  @override
  String get searchHint => 'Notlarda ara…';

  @override
  String get searchHintShortcut => 'Notlarda ara… (Ctrl+K)';

  @override
  String get searchTooltip => 'Notlarda ara';

  @override
  String get closeSearchTooltip => 'Aramayı kapat';

  @override
  String get newNoteTooltip => 'Yeni not (Ctrl+N)';

  @override
  String get viewAndFiltersTooltip => 'Görünüm ve filtreler';

  @override
  String get showNotePanelTooltip => 'Notu göster';

  @override
  String get hideNotePanelTooltip => 'Notu gizle';

  @override
  String get viewAndFiltersTitle => 'Görünüm ve filtreler';

  @override
  String get viewAll => 'Tümü';

  @override
  String get viewFocus => 'Odak';

  @override
  String get focusDepthNear => 'Yakın';

  @override
  String get focusDepthWide => 'Geniş';

  @override
  String focusBadge(String title) {
    return 'Odak · $title';
  }

  @override
  String get studyModeOff => 'Çalışma modu: Kapalı';

  @override
  String get studyModeHideTitles => 'Çalışma: Başlıkları gizle';

  @override
  String get studyModeHideLinks => 'Çalışma: Bağları gizle';

  @override
  String get studyModeHideAll => 'Çalışma: Hepsini gizle';

  @override
  String get revealAllTooltip => 'Gizlenenleri göster';

  @override
  String get connectNotesAction => 'Notları bağla (L)';

  @override
  String get exitConnectNotesAction => 'Bağlamayı bitir (L)';

  @override
  String get connectModeBanner => 'Bağlamak için bir nottan diğerine sürükle';

  @override
  String get linksSection => 'Bağlantılar';

  @override
  String get filterAll => 'Tümü';

  @override
  String get filterPlainLinks => 'Düz bağlar';

  @override
  String get tagsSection => 'Etiketler';

  @override
  String statsSummary(int notes, int links) {
    return '$notes not · $links bağ';
  }

  @override
  String get zoomInTooltip => 'Yakınlaştır';

  @override
  String get zoomOutTooltip => 'Uzaklaştır';

  @override
  String get fitViewTooltip => 'Ekrana sığdır (F)';

  @override
  String get newNoteDialogTitle => 'Yeni not';

  @override
  String get newNoteHint => 'Not başlığı (örn. Kuvvetler Ayrılığı)';

  @override
  String get cancel => 'İptal';

  @override
  String get create => 'Oluştur';

  @override
  String get save => 'Kaydet';

  @override
  String get edit => 'Düzenle';

  @override
  String get close => 'Kapat';

  @override
  String get connectDialogTitle => 'Notları bağla';

  @override
  String get loadingTitle => 'Notlar yükleniyor…';

  @override
  String get loadingDetail =>
      'Markdown dosyaları okunuyor ve bağlantılar çıkarılıyor.';

  @override
  String get errorTitle => 'Klasör açılamadı';

  @override
  String get emptyTitle => 'Markdown notu bulunamadı';

  @override
  String get emptyDetail =>
      'Bu klasörde henüz .md dosyası yok. Başka bir klasör açabilir veya örnek notlara bakabilirsin.';

  @override
  String get guideBroader => 'Üst kavramlar';

  @override
  String get guideNarrower => 'Alt kavramlar';

  @override
  String get guideBasisCause => 'Dayanak ve neden';

  @override
  String get guideExceptionContrast => 'İstisna ve zıtlık';

  @override
  String get relParent => 'Üst kavram';

  @override
  String get relChild => 'Alt kavram';

  @override
  String get relBasis => 'Dayanak';

  @override
  String get relCause => 'Neden';

  @override
  String get relException => 'İstisna';

  @override
  String get relContrast => 'Zıtlık';

  @override
  String get noNoteSelected => 'Okumak veya düzenlemek için bir nota tıkla.';

  @override
  String get focusNoteTooltip => 'Bu nota odaklan';

  @override
  String get expandPanelTooltip => 'Paneli genişlet';

  @override
  String get restorePanelTooltip => 'Paneli daralt';

  @override
  String get savedLabel => 'Kaydedildi';

  @override
  String get unsavedLabel => 'Düzenleniyor…';

  @override
  String get savingLabel => 'Kaydediliyor…';

  @override
  String connectionsTitle(int count) {
    return 'Bağlantılar ($count)';
  }

  @override
  String get addLink => 'Bağ ekle';

  @override
  String get noConnectionsYet => 'Henüz bağlantı yok.';

  @override
  String get outgoingLinks => 'Bağlandıkları';

  @override
  String get incomingLinks => 'Buraya bağlananlar';

  @override
  String get targetNoteHint => 'Hedef not başlığı';

  @override
  String get optionalConditionHint => 'Koşul veya açıklama (isteğe bağlı)';

  @override
  String get missingNoteBanner => 'Bu not henüz oluşturulmamış.';

  @override
  String get createNoteButton => 'Notu oluştur';

  @override
  String get emptyNoteBody =>
      'Henüz içerik yok. Yazmaya başlamak için Düzenle\'ye bas.';

  @override
  String get editorEmptyHint => 'Yazmaya başlayın…';

  @override
  String get windowMinimize => 'Küçült';

  @override
  String get windowMaximize => 'Ekranı büyüt';

  @override
  String get windowRestore => 'Geri yükle';

  @override
  String get linkSuggestionsPrefix => 'Bağ →';

  @override
  String get advancedFrontmatterTooltip =>
      'Not özelliklerini (YAML) göster/gizle';

  @override
  String get removeLinkTooltip => 'Bağlantıyı kaldır';

  @override
  String get changeLinkTypeTooltip => 'Bağlantı türünü değiştir';

  @override
  String get quickLinkButton => '[[Bağ]]';

  @override
  String get quickRelationButton => 'tür:: [[ ]]';

  @override
  String get updatesTitle => 'Güncellemeler';

  @override
  String get updatesManagedByFlathub =>
      'Güncellemeler Flathub tarafından yönetiliyor. Yeni sürümleri Flathub otomatik kurar.';

  @override
  String get checkingUpdates => 'Güncellemeler kontrol ediliyor…';

  @override
  String updateVersionAvailable(String tag) {
    return 'Locus $tag sürümü hazır';
  }

  @override
  String downloadingProgress(int percent) {
    return 'İndiriliyor… %$percent';
  }

  @override
  String get updateVerifiedReady => 'Doğrulandı · Kuruluma hazır';

  @override
  String get updateDownloadedReady => 'İndirildi · Kuruluma hazır';

  @override
  String get upToDate => 'En güncel sürümü kullanıyorsun.';

  @override
  String get openInstaller => 'Kurulumu aç';

  @override
  String get downloadUpdate => 'Güncellemeyi indir';

  @override
  String get updateRestarting =>
      'Güncelleme kuruluyor ve yeniden başlatılıyor…';

  @override
  String get updateInstallerOpened =>
      'Sistem kurulumu açıldı. Tamamlamak için adımları izle.';

  @override
  String get updateManualInstall =>
      'İndirilenler klasörü açıldı. Kurulumu oradan tamamlayabilirsin.';

  @override
  String get updateSignatureInvalid =>
      'Güncelleme imzası doğrulanamadı. Güncelleme reddedildi.';

  @override
  String get checkAgain => 'Tekrar kontrol et';

  @override
  String get recentFolders => 'Son klasörler';

  @override
  String get foldersSection => 'Klasörler';

  @override
  String get vaultRootFolder => 'Kasa kökü';

  @override
  String get folderFieldLabel => 'Klasör';

  @override
  String get hideFolderTooltip => 'Klasörü graftan gizle';

  @override
  String get showFolderTooltip => 'Klasörü grafta göster';

  @override
  String folderScopeBadge(String folder) {
    return 'Klasör · $folder';
  }

  @override
  String get autoArrangeTooltip => 'Otomatik yerleştir';

  @override
  String get quickCardTitle => 'Yeni kavram kartı';

  @override
  String get quickCardSummaryHint =>
      'Temel kural veya tek cümlelik özet (isteğe bağlı)';

  @override
  String get quickLinkedCardTitle => 'Yeni bağlı kavram';

  @override
  String get relationTypeLabel => 'Bağ türü';

  @override
  String get filesTooltip => 'Dosyalar';

  @override
  String get filesTitle => 'Dosyalar';

  @override
  String get commandPaletteTitle => 'Komut paleti';

  @override
  String get commandPaletteHint => 'Komut yaz…';

  @override
  String get quickSwitcherTitle => 'Hızlı geçiş';

  @override
  String get quickSwitcherHint => 'Nota geç…';

  @override
  String get globalSearchTitle => 'Kasa genelinde ara';

  @override
  String get globalSearchHint => 'Notlarda ara…';

  @override
  String get contextPanelTitle => 'Not panelleri';

  @override
  String get settingsTitle => 'Ayarlar';

  @override
  String get dailyNoteCommand => 'Bugünün günlük notunu aç';

  @override
  String get newFromTemplateCommand => 'Şablondan yeni not…';

  @override
  String get toggleBookmarkCommand => 'Yer imine ekle / kaldır';

  @override
  String get openBookmarksCommand => 'Yer imleri';

  @override
  String get newFolderCommand => 'Yeni klasör…';

  @override
  String get renameCommand => 'Yeniden adlandır…';

  @override
  String get moveCommand => 'Klasöre taşı…';

  @override
  String get deleteToTrashCommand => 'Çöpe taşı';

  @override
  String get trashTitle => 'Çöp kutusu';

  @override
  String get trashEmpty => 'Çöp kutusu boş';

  @override
  String get restoreCommand => 'Geri yükle';

  @override
  String restoredMessage(String path) {
    return '$path geri yüklendi';
  }

  @override
  String trashedMessage(String path) {
    return 'Çöpe taşındı: $path';
  }

  @override
  String get renameDialogTitle => 'Yeniden adlandır';

  @override
  String get moveDialogTitle => 'Klasöre taşı';

  @override
  String get newFolderDialogTitle => 'Yeni klasör';

  @override
  String get nameLabel => 'Ad';

  @override
  String get folderPathHint => 'Klasör (isteğe bağlı, ör. Notlar/Alt)';

  @override
  String get confirmLabel => 'Onayla';

  @override
  String get actionsLabel => 'İşlemler';

  @override
  String get explorerNoVault => 'Dosyaları görmek için bir kasa klasörü aç.';

  @override
  String get searchNoResults => 'Sonuç yok';

  @override
  String get searchingLabel => 'Aranıyor…';

  @override
  String searchResultCount(int count) {
    return '$count sonuç';
  }

  @override
  String get searchHistory => 'Son aramalar';

  @override
  String get searchClearHistory => 'Geçmişi temizle';

  @override
  String get searchOperatorsHint =>
      'Dene: tag:hukuk, path:notlar, line:(a b), -hariç, /regex/';

  @override
  String get commandPaletteEmpty => 'Eşleşen komut yok';

  @override
  String get quickSwitcherEmpty => 'Eşleşen not yok';

  @override
  String get settingsGeneral => 'Genel';

  @override
  String get settingsFiles => 'Dosyalar ve bağlantılar';

  @override
  String get settingsEditor => 'Düzenleyici';

  @override
  String get settingsAppearance => 'Görünüm';

  @override
  String get settingsShortcuts => 'Kısayollar';

  @override
  String get settingsModules => 'Modüller';

  @override
  String get settingsLanguage => 'Dil';

  @override
  String get settingsFontSize => 'Yazı boyutu';

  @override
  String get settingsReducedMotion => 'Hareketi azalt';

  @override
  String get settingsDailyFolder => 'Günlük notlar klasörü';

  @override
  String get settingsTemplatesFolder => 'Şablonlar klasörü';

  @override
  String get settingsBookmarks => 'Yer imleri';

  @override
  String get settingsResetShortcuts => 'Tüm kısayolları sıfırla';

  @override
  String get settingsShortcutHint => 'Düzenlemek için bir kısayola tıkla';

  @override
  String get settingsModuleEnabled => 'Etkin';

  @override
  String settingsModuleRequiredBy(String modules) {
    return 'Bağımlı: $modules';
  }

  @override
  String get shortcutEditTitle => 'Kısayolu düzenle';

  @override
  String get shortcutPlaceholder => 'ör. Ctrl+Shift+F';

  @override
  String get shortcutInvalid => 'Kısayol anlaşılamadı';

  @override
  String get shortcutSaved => 'Kısayol kaydedildi';

  @override
  String get settingsSaved => 'Ayarlar kaydedildi';

  @override
  String get templateChooserTitle => 'Bir şablon seç';

  @override
  String templateEmpty(String folder) {
    return '$folder klasöründe şablon yok';
  }

  @override
  String get templateCreatedNote => 'Şablondan not oluşturuldu';

  @override
  String get templatesFallbackTitle => 'Not';

  @override
  String get bookmarksEmpty => 'Henüz yer imi yok';

  @override
  String get bookmarkAdded => 'Yer imine eklendi';

  @override
  String get bookmarkRemoved => 'Yer imi kaldırıldı';

  @override
  String get panelBacklinks => 'Geri bağlantılar';

  @override
  String get panelOutgoing => 'Giden bağlantılar';

  @override
  String get panelUnlinked => 'Bağlantısız anmalar';

  @override
  String get panelOutline => 'Anahat';

  @override
  String get panelProperties => 'Özellikler';

  @override
  String get panelTags => 'Etiketler';

  @override
  String get panelLocalGraph => 'Yerel graf';

  @override
  String get panelNoNote => 'Bağlantılarını görmek için bir not seç.';

  @override
  String get panelEmpty => 'Burada henüz bir şey yok';

  @override
  String get panelUnresolved => 'Çözülmemiş bağlantılar';

  @override
  String get propertyKey => 'Özellik';

  @override
  String get propertyValue => 'Değer';

  @override
  String get addProperty => 'Özellik ekle';

  @override
  String get removeProperty => 'Kaldır';

  @override
  String get propertyAdded => 'Özellik kaydedildi';

  @override
  String get propertyRemoved => 'Özellik kaldırıldı';

  @override
  String get tagFilterHint => 'Etiket filtrele';

  @override
  String get editorFindHint => 'Notta ara';

  @override
  String get editorReplaceHint => 'Şununla değiştir';

  @override
  String get editorReplace => 'Değiştir';

  @override
  String get editorReplaceAll => 'Tümünü değiştir';

  @override
  String get editorFindNext => 'Sonraki eşleşme';

  @override
  String get editorHistoryTooltip => 'Sürüm geçmişi';

  @override
  String get historyTitle => 'Sürüm geçmişi';

  @override
  String get historyEmpty => 'Henüz kayıtlı sürüm yok';

  @override
  String get historyRestore => 'Geri yükle';

  @override
  String get historyRestored => 'Sürüm geri yüklendi';

  @override
  String historySnapshotAt(String date) {
    return '$date';
  }

  @override
  String wordCountLabel(int words, int chars) {
    return '$words kelime · $chars karakter';
  }

  @override
  String get saveConflict =>
      'Bu not diskte değişti. Tekrar kaydetmeden önce yeniden yükle.';

  @override
  String wordCountOnly(int words) {
    return '$words kelime';
  }

  @override
  String get noteConflictReload => 'Diskten yeniden yükle';

  @override
  String get noteConflictKeep => 'Benim sürümümü koru';

  @override
  String get tabsTitle => 'Açık sekmeler';

  @override
  String get splitRight => 'Sağa böl';

  @override
  String get splitDown => 'Aşağı böl';

  @override
  String get closeTab => 'Sekmeyi kapat';

  @override
  String get workspaceTitle => 'Çalışma alanı';

  @override
  String get workspaceEmpty => 'Açık not yok';

  @override
  String get commandToggleStudy => 'Çalışma modunu değiştir';

  @override
  String get commandToggleView => 'Graf görünümünü değiştir';

  @override
  String get commandFitView => 'Grafı ekrana sığdır';

  @override
  String get commandToggleLinkMode => 'Bağlama modunu değiştir';

  @override
  String get commandNewNote => 'Yeni not';

  @override
  String get commandOpenVault => 'Kasa klasörü aç…';

  @override
  String get commandReloadVault => 'Kasayı yenile';

  @override
  String get commandLoadDemo => 'Demo notlarını yükle';

  @override
  String get commandOpenSettings => 'Ayarları aç';

  @override
  String get commandOpenFiles => 'Dosya gezginini aç/kapat';

  @override
  String get commandToggleContextPanel => 'Not panellerini aç/kapat';

  @override
  String get commandCheckUpdates => 'Güncellemeleri denetle';

  @override
  String get moduleGraphName => 'Kavram grafiği';

  @override
  String get moduleGraphDesc => 'Ağ, odak merceği ve hatırlama görünümleri';

  @override
  String get moduleFilesName => 'Dosya gezgini';

  @override
  String get moduleFilesDesc =>
      'Notları gezin, oluştur, adlandır, taşı ve çöpe at';

  @override
  String get moduleSearchName => 'Arama ve hızlı geçiş';

  @override
  String get moduleSearchDesc =>
      'Kasa genelinde tam metin arama ve hızlı not geçişi';

  @override
  String get moduleEditorName => 'Düzenleyici';

  @override
  String get moduleEditorDesc =>
      'Markdown kaynak ve okuma görünümleri, geçmiş ve yer imleri';

  @override
  String get moduleDailyName => 'Günlük notlar';

  @override
  String get moduleDailyDesc => 'Bugünün notunu oluştur ve aç';

  @override
  String get moduleTemplatesName => 'Şablonlar';

  @override
  String get moduleTemplatesDesc => 'Şablon dosyalarından not oluştur';

  @override
  String get moduleCommandsName => 'Komut paleti';

  @override
  String get moduleCommandsDesc => 'Herhangi bir komutu klavyeden çalıştır';

  @override
  String get modulePanelsName => 'Not panelleri';

  @override
  String get modulePanelsDesc =>
      'Geri bağlantılar, giden bağlantılar, anahat, özellikler ve etiketler';

  @override
  String get moduleBookmarksName => 'Yer imleri';

  @override
  String get moduleBookmarksDesc => 'Notları hızlı erişim için yer imine ekle';

  @override
  String backlinkFrom(String source) {
    return '$source notundan';
  }

  @override
  String get newPropertyDialogTitle => 'Özellik ekle';

  @override
  String get newFolderCreated => 'Klasör oluşturuldu';

  @override
  String renamedTo(String name) {
    return '$name olarak yeniden adlandırıldı';
  }

  @override
  String movedTo(String path) {
    return '$path konumuna taşındı';
  }

  @override
  String get noteCreated => 'Not oluşturuldu';

  @override
  String get noChangesLabel => 'Değişiklik yok';

  @override
  String get openNoteTooltip => 'Notu aç';

  @override
  String get moduleDisabledHint => 'Modül şu anda devre dışı';

  @override
  String get providerLabel => 'Hata';

  @override
  String get pluginsTitle => 'Eklentiler';

  @override
  String get pluginsReload => 'Eklentileri yenile';

  @override
  String get pluginPermissions => 'İzinler';

  @override
  String get pluginCommands => 'Komutlar';

  @override
  String get pluginViews => 'Görünümler';

  @override
  String get pluginLogs => 'Kayıtlar';

  @override
  String get pluginApproveTitle => 'Eklentiye izin verilsin mi?';

  @override
  String pluginApproveBody(String name) {
    return '$name şu izinleri istiyor:';
  }

  @override
  String get pluginApprove => 'İzin ver';

  @override
  String get pluginEnabled => 'Etkin';

  @override
  String get pluginNoPlugins => '.locus/plugins içinde eklenti yok';

  @override
  String get pluginOpenView => 'Görünümü aç';

  @override
  String get pluginLoaded => 'Yüklendi';

  @override
  String get pluginNotLoaded => 'Yüklenmedi';

  @override
  String get pluginApproved => 'Onaylı';

  @override
  String pluginDataFolderHint(String id) {
    return 'Eklenti verisi .locus/plugins/$id/data.json içinde tutulur';
  }

  @override
  String get pluginRunCommand => 'Çalıştır';

  @override
  String get pluginSaveSettings => 'Ayarları kaydet';

  @override
  String get pluginSettingsSaved => 'Ayarlar kaydedildi';

  @override
  String get relationQueryTitle => 'İlişki sorgusu';

  @override
  String get relationQueryAllTypes => 'Tüm türler';

  @override
  String get relationQueryQualifiedOnly => 'Sadece koşullu';

  @override
  String get relationQueryEmpty => 'Eşleşen ilişki yok';

  @override
  String relationQueryCount(int count) {
    return '$count ilişki';
  }

  @override
  String get relationQueryFilterHint => 'İlişkileri filtrele…';

  @override
  String get commandRelationQuery => 'İlişki sorgusunu aç';

  @override
  String get localGraphHint => 'Açmak için bir komşuya dokun';

  @override
  String get ribbonFiles => 'Dosyalar';

  @override
  String get ribbonSearch => 'Ara';

  @override
  String get ribbonBookmarks => 'Yer imleri';

  @override
  String get ribbonQuickSwitcher => 'Hızlı geçiş';

  @override
  String get ribbonCommands => 'Komut paleti';

  @override
  String get ribbonGraph => 'Graf görünümü';

  @override
  String get ribbonRelations => 'İlişki sorgusu';

  @override
  String get ribbonSettings => 'Ayarlar';

  @override
  String get ribbonPlugins => 'Eklentiler';

  @override
  String get newTab => 'Yeni sekme';

  @override
  String get toggleLeftSidebar => 'Sol kenar çubuğunu aç/kapat';

  @override
  String get toggleRightSidebar => 'Sağ kenar çubuğunu aç/kapat';

  @override
  String get toggleRibbon => 'Şeridi aç/kapat';

  @override
  String statusBacklinks(Object count) {
    return '$count geri bağlantı';
  }

  @override
  String get statusEditing => 'Düzenleme';

  @override
  String get statusSource => 'Kaynak';

  @override
  String get statusReading => 'Okuma';

  @override
  String get commandNewTab => 'Yeni sekme';

  @override
  String get commandCloseTab => 'Aktif sekmeyi kapat';

  @override
  String get commandSplitRight => 'Sağa böl';

  @override
  String get commandSplitDown => 'Aşağı böl';

  @override
  String get commandToggleLeft => 'Sol kenar çubuğunu aç/kapat';

  @override
  String get commandToggleRight => 'Sağ kenar çubuğunu aç/kapat';

  @override
  String get commandGraphView => 'Graf görünümünü aç';

  @override
  String get commandBookmarks => 'Yer imlerini aç';

  @override
  String get commandFiles => 'Dosyaları göster';

  @override
  String get sidebarFiles => 'Dosyalar';

  @override
  String get sidebarSearch => 'Ara';

  @override
  String get sidebarBookmarks => 'Yer imleri';

  @override
  String get searchSidebarHint => 'Notlarda ara…';

  @override
  String get searchEmptyHint => 'Bu kasada aramak için yaz.';

  @override
  String get panelView => 'Panel';

  @override
  String get paneEmpty => 'Açık sekme yok. Şeritten bir görünüm aç.';

  @override
  String get tabMenuClose => 'Kapat';

  @override
  String get tabMenuPin => 'Sabitle';

  @override
  String get tabMenuUnpin => 'Sabitlemeyi kaldır';

  @override
  String get tabMenuSplitRight => 'Sağa böl';

  @override
  String get tabMenuSplitDown => 'Aşağı böl';

  @override
  String get tabMenuNewTab => 'Yeni sekme';

  @override
  String get vaultManagerTitle => 'Kasaları yönet';

  @override
  String get explorerSortNameAsc => 'Ad (A → Z)';

  @override
  String get explorerSortNameDesc => 'Ad (Z → A)';

  @override
  String get explorerSortModifiedNew => 'Değiştirilme (yeniden eskiye)';

  @override
  String get explorerSortModifiedOld => 'Değiştirilme (eskiden yeniye)';

  @override
  String get explorerSortTooltip => 'Sıralamayı değiştir';

  @override
  String get explorerExpandAll => 'Tümünü aç';

  @override
  String get explorerCollapseAll => 'Tümünü kapat';

  @override
  String get explorerAutoReveal => 'Aktif dosyayı otomatik göster';

  @override
  String get duplicateCommand => 'Çoğalt';

  @override
  String get copyPathCommand => 'Yolu kopyala';

  @override
  String get copyLocusUrlCommand => 'Locus URL\'sini kopyala';

  @override
  String get copyPathDone => 'Panoya kopyalandı';

  @override
  String get vaultCreateTitle => 'Yeni kasa oluştur';

  @override
  String get vaultOpenFolder => 'Klasörü kasa olarak aç';

  @override
  String get vaultNameLabel => 'Kasa adı';

  @override
  String get vaultParentLabel => 'Üst klasör';

  @override
  String get vaultBrowseFolder => 'Gözat…';

  @override
  String get vaultCreateAction => 'Kasa oluştur';

  @override
  String get vaultOpenAction => 'Aç';

  @override
  String get vaultRenameAction => 'Kasayı yeniden adlandır';

  @override
  String get vaultMoveAction => 'Kasayı taşı';

  @override
  String get vaultCopyPathAction => 'Yolu kopyala';

  @override
  String get vaultCopyIdAction => 'Kasa kimliğini kopyala';

  @override
  String get vaultRemoveAction => 'Listeden kaldır';

  @override
  String get vaultActiveBadge => 'Açık';

  @override
  String get vaultCreatedNotice => 'Kasa oluşturuldu';

  @override
  String get vaultRenamedNotice => 'Kasa yeniden adlandırıldı';

  @override
  String get vaultMovedNotice => 'Kasa taşındı';

  @override
  String get vaultManagerEmpty =>
      'Henüz kasa yok. Bir klasör aç ya da yeni kasa oluştur.';

  @override
  String get vaultRenameTitle => 'Kasayı yeniden adlandır';

  @override
  String get vaultMoveTitle => 'Kasayı taşı';

  @override
  String get vaultMoveParentLabel => 'Yeni üst klasör';

  @override
  String get vaultExistsError => 'Bu adda bir klasör zaten var.';

  @override
  String get vaultPathLabel => 'Yol';

  @override
  String get editorModeLive => 'Canlı önizleme';

  @override
  String get editorModeSource => 'Kaynak';

  @override
  String get tabMenuStack => 'Sekmeleri yığ';

  @override
  String get tabMenuUnstack => 'Sekmeleri ayır';

  @override
  String get openInNewTab => 'Yeni sekmede aç';

  @override
  String get openToRight => 'Sağda aç';

  @override
  String get revealInFilesystem => 'Dosya yöneticisinde göster';

  @override
  String get openInDefaultApp => 'Varsayılan uygulamada aç';

  @override
  String get searchInFolder => 'Klasörde ara';

  @override
  String get trashSelected => 'Seçilenleri çöp kutusuna taşı';

  @override
  String get moveSelected => 'Seçilenleri klasöre taşı…';

  @override
  String selectedCount(int count) {
    return '$count seçili';
  }

  @override
  String confirmDeleteTitle(String name) {
    return '$name silinsin mi?';
  }

  @override
  String get confirmDeleteBody => 'Dosya kasa çöp kutusuna taşınacak.';

  @override
  String get deletePermanently => 'Kalıcı olarak sil';

  @override
  String get settingsTrashBehavior => 'Silinen dosyalar';

  @override
  String get settingsTrashVault => 'Kasa çöp kutusuna taşı (.trash)';

  @override
  String get settingsTrashPermanent => 'Kalıcı olarak sil';

  @override
  String get settingsConfirmDelete => 'Dosya silmeden önce onay sor';

  @override
  String get slashHeading1 => 'Başlık 1';

  @override
  String get slashHeading2 => 'Başlık 2';

  @override
  String get slashBulletList => 'Madde listesi';

  @override
  String get slashNumberedList => 'Numaralı liste';

  @override
  String get slashTaskList => 'Görev listesi';

  @override
  String get slashQuote => 'Alıntı';

  @override
  String get slashCallout => 'Çağrı bloğu';

  @override
  String get slashCodeBlock => 'Kod bloğu';

  @override
  String get slashTable => 'Tablo';

  @override
  String get slashDivider => 'Ayırıcı';

  @override
  String get slashInternalLink => 'İç bağlantı';

  @override
  String get pinnedNoteTitle => 'Sabitlenmiş not';

  @override
  String get calloutTitle => 'Çağrı';

  @override
  String get copyCode => 'Kodu kopyala';

  @override
  String get searchSortRelevance => 'İlgi düzeyi';

  @override
  String get searchSortFileName => 'Dosya adı (A → Z)';

  @override
  String get searchSortModifiedNew => 'Değiştirilme (yeniden eskiye)';

  @override
  String get searchSortModifiedOld => 'Değiştirilme (eskiden yeniye)';

  @override
  String get searchMatchCase => 'Büyük/küçük harf eşleşsin';

  @override
  String get searchRegex => 'Düzenli ifade';

  @override
  String get searchCollapse => 'Sonuçları daralt';

  @override
  String get searchExplain => 'Arama terimlerini açıkla';

  @override
  String get searchCopy => 'Arama sonuçlarını kopyala';

  @override
  String get searchSave => 'Aramayı kaydet';

  @override
  String get searchSaved => 'Kayıtlı aramalar';

  @override
  String searchResultsCount(int count, String ms) {
    return '$count sonuç · $ms ms';
  }

  @override
  String get searchExplainTitle => 'Bu sorgunun okunuşu';

  @override
  String get searchExplainFilter => 'Filtre';

  @override
  String get searchExplainPhrase => 'Tam ifade';

  @override
  String get searchExplainRegex => 'Düzenli ifade';

  @override
  String get searchExplainNegation => 'Hariç tutulan terim';

  @override
  String get searchExplainOr => 'İki taraftan biri';

  @override
  String get searchExplainTerm => 'Arama terimi';

  @override
  String get searchExplainProperty => 'Özellik';

  @override
  String get searchExplainTask => 'Görev filtresi';

  @override
  String get commandPinned => 'Sabitlenmiş';

  @override
  String get commandPinCommand => 'Komutu sabitle';

  @override
  String get commandUnpinCommand => 'Sabitlemeyi kaldır';

  @override
  String quickCreate(String name) {
    return '\"$name\" oluştur';
  }

  @override
  String get quickFileMenu => 'Dosya işlemleri';

  @override
  String get renameDialogTitleExisting => 'Notu yeniden adlandır';

  @override
  String get clearHistory => 'Temizle';

  @override
  String get saveLayout => 'Düzeni kaydet';

  @override
  String get layoutNameHint => 'Düzen adı';

  @override
  String get loadLayout => 'Yükle';

  @override
  String get deleteLayout => 'Düzeni sil';

  @override
  String get noSavedLayouts => 'Henüz kayıtlı düzen yok.';

  @override
  String get layoutSaved => 'Düzen kaydedildi';

  @override
  String get layoutLoaded => 'Düzen yüklendi';

  @override
  String get workspaceLayoutsTitle => 'Çalışma alanı düzenleri';

  @override
  String get settingsHotkeys => 'Kısayollar';

  @override
  String get settingsCorePlugins => 'Çekirdek eklentiler';

  @override
  String get settingsPlugins => 'Topluluk eklentileri';

  @override
  String get settingsAbout => 'Hakkında';

  @override
  String get settingsSearchHint => 'Ayarlarda ara…';

  @override
  String get settingsNoResults => 'Eşleşen ayar yok';

  @override
  String get settingsVersion => 'Sürüm';

  @override
  String get settingsTheme => 'Tema';

  @override
  String get settingsThemeNeomodern => 'Neomodern (Monokrom + REC)';

  @override
  String get settingsEditorLiveDefault => 'Varsayılan düzenleme modu';

  @override
  String get settingsEditorLivePreview => 'Canlı önizleme';

  @override
  String get settingsEditorSource => 'Kaynak';

  @override
  String get settingsAboutText =>
      'Locus — tipli ilişkilerle yerel-öncelikli Markdown bilgi grafiği.';

  @override
  String get settingsPluginCenterHint =>
      'Eklentileri eklenti yöneticisinden açıp kapatın ve yapılandırın.';

  @override
  String get settingsOpenPluginManager => 'Eklenti yöneticisini aç';

  @override
  String get settingsInterface => 'Arayüz';

  @override
  String get mobileBack => 'Geri';

  @override
  String get mobileForward => 'İleri';

  @override
  String get mobileMore => 'Diğer seçenekler';

  @override
  String get mobileTabs => 'Sekmeler';

  @override
  String get mobileEditorBold => 'Kalın';

  @override
  String get mobileFormattingTooltip => 'Biçimlendirme';

  @override
  String get mobileCursorIndentTooltip => 'İmleç ve girinti';

  @override
  String get mobileHideKeyboard => 'Klavyeyi kapat';

  @override
  String get mobileInsert => 'Ekle';

  @override
  String get mobileItalic => 'İtalik';

  @override
  String get mobileChecklist => 'Kontrol listesi';

  @override
  String get mobileQuote => 'Alıntı';

  @override
  String get mobileInlineCode => 'Satır içi kod';

  @override
  String get mobileStrikethrough => 'Üstü çizili';

  @override
  String get mobileHighlight => 'Vurgu';

  @override
  String get mobileMoveLeft => 'Sola taşı';

  @override
  String get mobileMoveRight => 'Sağa taşı';

  @override
  String get mobileMoveUp => 'Yukarı taşı';

  @override
  String get mobileMoveDown => 'Aşağı taşı';

  @override
  String get mobileOutdent => 'Girintiyi azalt';

  @override
  String get mobileIndent => 'Girintiyi artır';

  @override
  String get mobileToggleMode => 'Canlı önizleme / Kaynak';

  @override
  String get mobileFind => 'Notta bul';

  @override
  String get undoLabel => 'Geri al';

  @override
  String get redoLabel => 'Yinele';

  @override
  String get pluginInstallFolder => 'Klasörden ekle';

  @override
  String get pluginInstallZip => '.zip\'ten ekle';

  @override
  String get pluginUninstall => 'Kaldır';

  @override
  String pluginUninstallConfirm(String name) {
    return '\"$name\" eklentisi kaldırılsın mı?';
  }

  @override
  String pluginInstalled(String name) {
    return 'Eklenti kuruldu: $name';
  }

  @override
  String get settingsThemeSystem => 'Sistem (otomatik)';

  @override
  String get settingsThemeImport => 'JSON tema içe aktar';

  @override
  String settingsThemeImported(String name) {
    return 'Tema içe aktarıldı: $name';
  }

  @override
  String settingsThemeImportError(String error) {
    return 'Tema içe aktarılamadı: $error';
  }

  @override
  String get settingsThemeDelete => 'Temayı sil';

  @override
  String get settingsThemeCustom => 'Özel';

  @override
  String get settingsThemeVaultRequired =>
      'Özel tema içe aktarmak için yerel bir kasa açın.';

  @override
  String get pluginInstall => 'Kur';

  @override
  String get pluginBundledCatalogTitle => 'Resmi Hazır Eklentiler (API v2)';

  @override
  String get settingsEditorDefaultView => 'Notlar için varsayılan görünüm';

  @override
  String get settingsEditorViewEdit => 'Düzenleme (Canlı önizleme)';

  @override
  String get settingsEditorViewReading => 'Okuma görünümü';

  @override
  String get quickNotesTitle => 'Hızlı notlar';

  @override
  String get quickNotesPlaceholder => 'Bir not al...';

  @override
  String get quickNotesPinned => 'Sabitlenenler';

  @override
  String get quickNotesOthers => 'Diğerleri';

  @override
  String get quickNotesChecklist => 'Kontrol listesi';

  @override
  String get quickNotesPhoto => 'Fotoğraf';

  @override
  String get pdfCitePage => 'Sayfayı alıntıla';

  @override
  String get pdfOpenExternal => 'Dış uygulamada aç';

  @override
  String get mediaRecordVoice => 'Ses kaydet';

  @override
  String get mediaStopRecording => 'Kaydı durdur';

  @override
  String get mediaCapturePhoto => 'Fotoğraf çek';

  @override
  String get mediaInsertTimestamp => 'Zaman damgası ekle';

  @override
  String get mediaPlay => 'Oynat';

  @override
  String get mediaPause => 'Duraklat';

  @override
  String get rssTitle => 'RSS Okuyucu';

  @override
  String get rssAllItems => 'Tümü';

  @override
  String get rssUnread => 'Okunmamış';

  @override
  String get rssStarred => 'Yıldızlı';

  @override
  String get rssFeeds => 'Akışlar';

  @override
  String get rssAddFeed => 'Akış ekle';

  @override
  String get rssRefreshAll => 'Tümünü yenile';

  @override
  String get rssRules => 'Kurallar';

  @override
  String get rssOpml => 'OPML';

  @override
  String get rssSearchHint => 'Makalelerde ara...';

  @override
  String get rssRichHtml => 'Zengin HTML';

  @override
  String get rssMarkdownView => 'Markdown';

  @override
  String get rssOpenInBrowser => 'Tarayıcıda aç';

  @override
  String get rssFetchFullText => 'Tam metni çek';

  @override
  String get rssSaveToVault => 'Kasaya kaydet';

  @override
  String get rssOpenSavedNote => 'Notu aç';

  @override
  String get rssQuoteToNote => 'Alıntıla';

  @override
  String get rssMarkRead => 'Okundu işaretle';

  @override
  String get rssMarkUnread => 'Okunmadı işaretle';

  @override
  String get rssStar => 'Yıldızla';

  @override
  String get rssUnstar => 'Yıldızı kaldır';

  @override
  String get rssNoFeeds =>
      'Henüz akış yok. Yeni bir akış ekleyin veya OPML dosyası içe aktarın.';

  @override
  String get rssNoItems => 'Bu filtreye uyan makale yok.';

  @override
  String get rssSelectItem => 'Okumak için bir makale seçin.';

  @override
  String get rssFeedUrlHint => 'Site, RSS, Atom, JSON Feed veya YouTube adresi';

  @override
  String get rssFolderHint => 'Klasör (isteğe bağlı)';

  @override
  String get rssTargetFolderHint => 'Kasa hedef klasörü';

  @override
  String get rssAutoSaveMode => 'Otomatik kaydetme modu';

  @override
  String get rssModeManual => 'Manuel (sadece oku)';

  @override
  String get rssModeStar => 'Yıldızla → Kasaya kaydet';

  @override
  String get rssModeRules => 'Kurala göre otomatik kaydet';

  @override
  String get rssModeDigest => 'Günlük özet';

  @override
  String get rssFetchFullTextOpt => 'Kaydederken tam metni çek';

  @override
  String get rssDownloadImagesOpt => 'Görselleri yerele indir';

  @override
  String get rssAddRule => 'Kural ekle';

  @override
  String get rssRuleNameHint => 'Kural adı';

  @override
  String get rssRulePatternHint => 'Anahtar kelime veya regex deseni';

  @override
  String get rssRuleRegex => 'Regex kullan';

  @override
  String get rssRuleTagsHint => 'Etiketler (virgülle ayrılmış)';

  @override
  String get rssOpmlImport => 'OPML içe aktar';

  @override
  String get rssOpmlExport => 'OPML dışa aktar';

  @override
  String get rssPodcastPlay => 'Bölümü oynat';

  @override
  String get rssQuoteDialogTitle => 'Nota alıntı gönder';

  @override
  String get rssQuoteHint => 'Alıntı metnini düzenleyin...';

  @override
  String get rssSendQuote => 'Alıntıyı ekle';

  @override
  String get tabMenuCloseAll => 'Tüm sekmeleri kapat';

  @override
  String get vaultSafetyTitle => 'Yedek ve sağlık';

  @override
  String get vaultSafetyDescription =>
      'Notları, ekleri, temaları ve eklentileri yedekle. Geri yükleme her zaman yeni bir kasa klasörü oluşturur; mevcut kasayı değiştirmez.';

  @override
  String get vaultBackupAction => 'Kasadan yedek al';

  @override
  String get vaultRestoreAction => 'Yedekten geri yükle…';

  @override
  String get vaultHealthAction => 'Kasa sağlığını denetle';

  @override
  String get vaultBackupRequiresVault => 'Önce yerel bir kasa aç.';

  @override
  String get vaultBackupSuccessTitle => 'Yedek oluşturuldu';

  @override
  String vaultBackupSummary(int files, String size) {
    return '$files dosya · $size';
  }

  @override
  String vaultBackupSkippedSymlinks(int count) {
    return '$count sembolik bağlantı atlandı';
  }

  @override
  String vaultRestoredNotice(String name) {
    return 'Yeni kasa olarak geri yüklendi: $name';
  }

  @override
  String get vaultHealthTitle => 'Kasa sağlığı';

  @override
  String vaultHealthSummary(int notes, int files) {
    return '$notes not · $files dosya';
  }

  @override
  String vaultHealthBrokenLinks(int count) {
    return 'Kırık bağlantı: $count';
  }

  @override
  String vaultHealthMissingAttachments(int count) {
    return 'Eksik ek: $count';
  }

  @override
  String vaultHealthOrphans(int count) {
    return 'Bağlantısız not: $count';
  }

  @override
  String vaultHealthEmptyNotes(int count) {
    return 'Boş not: $count';
  }

  @override
  String get vaultHealthNoIssues =>
      'Kırık bağlantı, eksik ek, bağlantısız veya boş not bulunamadı.';

  @override
  String get vaultHealthIssueBrokenLink => 'Kırık bağlantı';

  @override
  String get vaultHealthIssueMissingAttachment => 'Eksik ek';

  @override
  String get vaultHealthIssueOrphan => 'Bağlantısız not';

  @override
  String get vaultHealthIssueEmpty => 'Boş not';

  @override
  String vaultHealthMoreIssues(int count) {
    return '…ve $count tane daha';
  }

  @override
  String get pdfZoomOut => 'Uzaklaştır';

  @override
  String get pdfZoomIn => 'Yakınlaştır';

  @override
  String get pdfTextView => 'Metin görünümü';

  @override
  String get pdfHighlightMode => 'Vurgula';

  @override
  String get pdfHighlightModeHint =>
      'Bir bölümü vurgulamak için sayfada sürükle.';

  @override
  String get pdfHighlights => 'Vurgular';

  @override
  String get pdfNoHighlights =>
      'Henüz vurgu yok. Vurgula\'yı açıp sayfada sürükle.';

  @override
  String get pdfHighlightQuote => 'Alıntı (isteğe bağlı)';

  @override
  String get pdfHighlightNote => 'Not (isteğe bağlı)';

  @override
  String get pdfHighlightDelete => 'Vurguyu sil';

  @override
  String pdfHighlightGoToPage(int page) {
    return 'Sayfa $page';
  }

  @override
  String get pdfHighlightSendToNote => 'Nota aktar';

  @override
  String get pdfHighlightAdded => 'Vurgu nota aktarıldı';

  @override
  String get settingsTrashSystem => 'Sistem Çöp Kutusu';

  @override
  String get settingsCheckUpdates => 'Güncellemeleri denetle';

  @override
  String get settingsCheckUpdatesDesc =>
      'Locus\'un yeni sürümü için GitHub Releases\'ı denetle';

  @override
  String settingsThemeDeleteConfirm(String name) {
    return '\"$name\" özel teması silinsin mi?';
  }

  @override
  String get shortcutPressKeys => 'Bir tuş kombinasyonuna basın…';

  @override
  String shortcutConflictWarning(String command) {
    return 'Şu komuta atanmış: $command';
  }

  @override
  String get shortcutClear => 'Temizle';

  @override
  String get shortcutResetSingle => 'Sıfırla';

  @override
  String get settingsLanguageDesc => 'Arayüz görüntüleme dili';

  @override
  String get settingsEditorLiveDefaultDesc =>
      'Markdown notları için varsayılan düzenleme yüzeyi';

  @override
  String get settingsEditorDefaultViewDesc =>
      'Bir not açıldığında kullanılan mod';

  @override
  String get settingsConfirmDeleteDesc => 'Notları silmeden önce onay iste';

  @override
  String get settingsTrashBehaviorDesc =>
      'Silinen dosyaların nereye taşınacağı';

  @override
  String get settingsReducedMotionDesc =>
      'Arayüz animasyon ve geçişlerini azalt';

  @override
  String get vaultHealthFilterAll => 'Tümü';

  @override
  String get vaultHealthCreateNote => 'Not oluştur';

  @override
  String get vaultHealthOpenNote => 'Notu aç';

  @override
  String get vaultNameRequired => 'Bir kasa adı girin';

  @override
  String get vaultParentRequired => 'Bir üst klasör seçin';

  @override
  String get pluginsTabInstalled => 'Yüklü';

  @override
  String get pluginsTabCatalog => 'Yerleşik katalog';

  @override
  String get pluginsSearchHint => 'Eklentileri filtrele…';

  @override
  String get pluginSettingsToggle => 'Eklenti ayarları';

  @override
  String get relationColSource => 'Kaynak';

  @override
  String get relationColRelation => 'İlişki';

  @override
  String get relationColTarget => 'Hedef';

  @override
  String get relationColCondition => 'Koşul';

  @override
  String relationGhostCreateTitle(String name) {
    return '\"$name\" notu oluşturulsun mu?';
  }

  @override
  String get relationGhostCreateBody =>
      'Bu hedef henüz yok. Yeni not oluşturulup açılsın mı?';

  @override
  String get updateCancelDownload => 'İndirmeyi iptal et';

  @override
  String get updateDownloadCancelled => 'İndirme iptal edildi.';

  @override
  String get updateNetworkError =>
      'Güncelleme sunucusuna ulaşılamadı. İnternet bağlantını kontrol edip tekrar dene.';

  @override
  String updateDownloadingBytes(String received, String total) {
    return 'İndiriliyor $received / $total';
  }

  @override
  String get updateDownloadingUnknown => 'İndiriliyor…';

  @override
  String get mobileAttachImage => 'Görsel ekle';

  @override
  String get mobileMathBlock => 'Matematik bloğu (\$\$)';

  @override
  String get mobileH1 => 'Başlık 1';

  @override
  String get mobileH2 => 'Başlık 2';

  @override
  String get mobileH3 => 'Başlık 3';

  @override
  String get mobileBulletList => 'Madde listesi';

  @override
  String get mobileNumberedList => 'Numaralı liste';

  @override
  String get mobileWikiLink => 'Wiki bağlantısı';

  @override
  String get canvasAddText => 'Metin kartı';

  @override
  String get canvasAddNote => 'Not ekle';

  @override
  String get canvasAddGroup => 'Grup';

  @override
  String get canvasFitView => 'Ekrana sığdır';

  @override
  String get canvasDeleteSelected => 'Seçiliyi sil';

  @override
  String get canvasSearchNotesHint => 'Eklemek için not ara…';

  @override
  String get basesAddColumn => 'Yeni sütun';

  @override
  String get basesNewNote => 'Bu Base\'de yeni not';

  @override
  String get basesUnassigned => 'Atanmamış';

  @override
  String get quickNotesAllVault => 'Tüm kasa';

  @override
  String get quickNotesInboxOnly => 'Gelen kutusu';

  @override
  String get quickNotesEmptyInbox =>
      'Gelen kutusu boş. Yukarıdan hızlı not yakala veya tüm kasayı gör.';

  @override
  String get rssMarkAllRead => 'Tümünü okundu işaretle';

  @override
  String get rssDeleteFeed => 'Beslemeyi sil';

  @override
  String get rssRefreshFeed => 'Beslemeyi yenile';

  @override
  String get rssExportOpml => 'OPML dışa aktar';

  @override
  String get pdfGoToPageTitle => 'Sayfaya git';

  @override
  String get mediaOpenExternal => 'Harici oynatıcıda aç';

  @override
  String get mediaVideoExternalHint =>
      'Video oynatma sistem medya oynatıcında açılır.';

  @override
  String get mediaSpeedLabel => 'Hız';

  @override
  String get graphUnlockNode => 'Düğüm kilidini aç';

  @override
  String get graphLockNode => 'Düğümü kilitle';

  @override
  String localGraphDepth(int depth) {
    return 'Derinlik $depth';
  }

  @override
  String get tableTools => 'Tablo araçları';

  @override
  String get tableToolsNotInTable =>
      'İmleci önce bir Markdown tablosunun içine koyun.';

  @override
  String tableToolsSummary(Object cols, Object rows) {
    return '$rows satır · $cols sütun';
  }

  @override
  String get tableColumnAlignment => 'Sütun hizalama';

  @override
  String get tableAlignLeft => 'Sol';

  @override
  String get tableAlignCenter => 'Ortala';

  @override
  String get tableAlignRight => 'Sağ';

  @override
  String get tableAlignNone => 'Varsayılan';

  @override
  String get tableInsertRowBelow => 'Satır ekle';

  @override
  String get tableDeleteRow => 'Satırı sil';

  @override
  String get tableInsertColumnRight => 'Sütun ekle';

  @override
  String get tableDeleteColumn => 'Sütunu sil';

  @override
  String get exportHtml => 'HTML olarak dışa aktar';

  @override
  String get exportPdf => 'PDF olarak dışa aktar';

  @override
  String get printNote => 'Notu yazdır';

  @override
  String exportSuccess(String file) {
    return 'Kaydedildi: $file';
  }

  @override
  String get replaceTitle => 'Kasa genelinde bul ve değiştir';

  @override
  String get replaceModeFind => 'Bul ve değiştir';

  @override
  String get replaceModeTag => 'Etiketi yeniden adlandır';

  @override
  String get replaceFindLabel => 'Ara';

  @override
  String get replaceWithLabel => 'Şununla değiştir';

  @override
  String get replaceOldTag => 'Eski etiket';

  @override
  String get replaceNewTag => 'Yeni etiket';

  @override
  String get replaceCaseSensitive => 'Büyük/küçük harf';

  @override
  String get replaceWholeWord => 'Tam kelime';

  @override
  String replacePreviewSummary(int notes, int matches) {
    return '$notes not · $matches değişiklik';
  }

  @override
  String get replaceEmptyHint => 'Kasa genelinde önizleme için metin yazın.';

  @override
  String get replaceNoMatches => 'Eşleşme bulunamadı.';

  @override
  String get replacePreviewEmpty =>
      'Değişiklikleri önizlemek için arama yapın.';

  @override
  String get replaceApply => 'Değişiklikleri uygula';

  @override
  String replaceApplied(int count) {
    return '$count not güncellendi';
  }

  @override
  String get replaceConfirmTitle => 'Kasa değişiklikleri uygulansın mı?';

  @override
  String replaceConfirmBody(int notes, int matches) {
    return '$notes notta $matches değişiklik uygulanacak. Kurtarma anlık görüntüleri tutulur.';
  }

  @override
  String replaceMatchesCount(int count) {
    return '$count değişiklik';
  }

  @override
  String get commandGlobalReplace => 'Kasa genelinde bul ve değiştir';

  @override
  String get vaultHealthIssueUnusedAttachment => 'Kullanılmayan ek';

  @override
  String vaultHealthUnusedAttachments(int count) {
    return 'Kullanılmayan ekler: $count';
  }

  @override
  String get vaultHealthTrashAttachment => 'Çöp kutusuna taşı';

  @override
  String deleteNoteAttachmentsOption(int count) {
    return 'Bağlı $count eki de çöp kutusuna taşı';
  }

  @override
  String get historySnapshotLabel => 'Sürüm';

  @override
  String get historyCurrentLabel => 'Şimdi';

  @override
  String get historyNoDiff => 'Bu sürüm mevcut notla aynı.';

  @override
  String get extractSelectionToNote => 'Seçimi yeni nota çıkar';

  @override
  String get extractTitle => 'Yeni not başlığı';

  @override
  String get extractNoSelection => 'Önce düzenleme modunda metin seçin.';

  @override
  String get extractCreate => 'Çıkar';

  @override
  String extractSuccess(String title) {
    return '[[$title]] notu oluşturuldu';
  }

  @override
  String get mergeNoteCommand => 'Başka notla birleştir…';

  @override
  String get mergeDialogTitle => 'Notu birleştir';

  @override
  String get mergeSelectNote => 'Birleştirilecek notu seç';

  @override
  String get mergeDeleteSource => 'Kaynak notu çöp kutusuna taşı';

  @override
  String mergeSuccess(String title) {
    return '$title birleştirildi';
  }

  @override
  String get mergeNoNotes => 'Birleştirilecek başka not yok.';

  @override
  String get mergeAction => 'Birleştir';

  @override
  String get remindersTitle => 'Hatırlatıcılar';

  @override
  String get commandReminders => 'Tarihli görevler ve hatırlatıcılar';

  @override
  String get remindersEmpty =>
      'Tarihli açık görev yok. Bir göreve due:: YYYY-MM-DD veya 📅 YYYY-MM-DD ekleyin.';

  @override
  String remindersDueCount(int count) {
    return '$count vadesi geldi';
  }

  @override
  String get remindersShowAll => 'Tümünü göster';

  @override
  String get remindersUpcoming => 'Yaklaşan';

  @override
  String get remindersOverdue => 'Gecikmiş';

  @override
  String get remindersToday => 'Bugün';

  @override
  String reminderDue(String task) {
    return 'Görev zamanı: $task';
  }

  @override
  String get reminderOpenNote => 'Notu aç';

  @override
  String get onboardingTitle => 'Locus\'a hoş geldin';

  @override
  String get onboardingSubtitle =>
      'Notların, kaynakların ve fikirlerin için yerel-öncelikli bilgi omurgası — hiçbir şey cihazından çıkmaz.';

  @override
  String get onboardingPickVault => 'Kasamı seç';

  @override
  String get onboardingPickVaultDesc =>
      'Bu cihazdaki mevcut bir Markdown klasörünü aç.';

  @override
  String get onboardingTrySample => 'Örnek kasayla dene';

  @override
  String get onboardingTrySampleDesc =>
      'Hazır notlar ve bağlantılarla keşfet, sonra istediğin an değiştir.';

  @override
  String get onboardingImportNotion => 'Notion\'dan aktar';

  @override
  String get onboardingImportNotionDesc =>
      'Notion\'un Markdown & CSV dışa aktarım ZIP dosyasını yerel kasaya dönüştür.';

  @override
  String get onboardingSkip => 'Şimdilik atla';

  @override
  String onboardingImportFailed(String error) {
    return 'İçe aktarma başarısız: $error';
  }

  @override
  String get dropFilesHere => 'Dosyaları buraya bırak';

  @override
  String get dropFilesHint =>
      'Markdown not olur; görsel, PDF ve medya ek dosya olarak eklenir.';

  @override
  String droppedAttachmentsImported(int count) {
    return '$count ek içe aktarıldı';
  }

  @override
  String droppedNotesImported(int count) {
    return '$count not içe aktarıldı';
  }

  @override
  String droppedImportErrors(int count) {
    return '$count dosya içe aktarılamadı';
  }

  @override
  String get settingsSpellcheckLanguages => 'Etkin yazım denetimi dilleri';

  @override
  String get settingsSpellcheckLanguagesDesc =>
      'Bir kelime etkin dillerden herhangi birinde geçerliyse doğru sayılır.';

  @override
  String get spellcheckAddToDictionary => 'Sözlüğe ekle';

  @override
  String get settingsSpellcheck => 'Yazım denetimi (Türkçe + İngilizce)';

  @override
  String get settingsSpellcheckDesc =>
      'Bilinmeyen kelimelerin altını gömülü çevrimdışı sözlüklerle yerelde çizer; veri cihazdan çıkmaz.';

  @override
  String get spellcheckCommand => 'Yazım denetimi';

  @override
  String get spellcheckEmpty => 'Yazım hatası bulunamadı.';

  @override
  String get spellcheckNoSuggestions => 'Öneri yok';

  @override
  String get filePreview => 'Önizleme';

  @override
  String get fileOpenExternal => 'Sistem uygulamasında aç';

  @override
  String get fileCopyPath => 'Yolu kopyala';

  @override
  String csvSummary(Object cols, Object rows) {
    return '$rows satır · $cols sütun';
  }

  @override
  String get csvConvertBase => '.base\'e dönüştür';

  @override
  String csvConvertedBase(Object name) {
    return '$name oluşturuldu';
  }

  @override
  String get csvEmpty => 'Bu CSV dosyasında satır yok.';

  @override
  String csvTruncated(Object shown, Object total) {
    return 'İlk $shown/$total satır gösteriliyor.';
  }

  @override
  String get heicConvert => 'JPEG\'ye dönüştür';

  @override
  String get heicConverting => 'Dönüştürülüyor…';

  @override
  String get heicConvertFailed =>
      'Bu HEIC görseli çözülemedi. Önce JPEG\'ye dönüştürün.';

  @override
  String get svgLoadFailed => 'SVG dosyası yüklenemedi.';

  @override
  String get docxImportMarkdown => 'Markdown olarak aktar';

  @override
  String get docxImported => 'DOCX yeni bir Markdown notu olarak aktarıldı.';

  @override
  String get docxImportFailed => 'DOCX aktarılamadı.';

  @override
  String get docxEmpty => 'Bu DOCX belgesinde okunabilir metin yok.';

  @override
  String unknownFileSubtitle(Object size, Object type) {
    return '$type · $size';
  }

  @override
  String get emptyTrash => 'Çöp kutusu boş';

  @override
  String get focusMode => 'Odak modu';

  @override
  String get typewriterMode => 'Daktilo kaydırması';

  @override
  String get autoPair => 'Otomatik parantez kapatma';

  @override
  String get lockNoteTitle => 'Notu kilitle';

  @override
  String get lockNoteMenu => 'Notu kilitle…';

  @override
  String get lockRemoveMenu => 'Not kilidini kaldır';

  @override
  String get lockPassword => 'Parola';

  @override
  String get lockConfirmPassword => 'Parolayı doğrula';

  @override
  String get lockPasswordMismatch => 'Parolalar eşleşmiyor veya boş.';

  @override
  String get lockLockButton => 'Kilitle';

  @override
  String get lockLockedDone => 'Not şifrelenip kilitlendi.';

  @override
  String get lockRemoved => 'Not kilidi kaldırıldı.';

  @override
  String get lockFailed => 'Not kilidi işlemi başarısız.';

  @override
  String get lockNoteLockedHint =>
      'Bu not şifreli. Bu oturum için açmak üzere parolayı girin.';

  @override
  String get lockWrongPassword => 'Parola yanlış.';

  @override
  String get lockUnlock => 'Kilidi aç';

  @override
  String get supertagsTitle => 'Supertag\'ler';

  @override
  String get supertagsHint =>
      'Boş YAML alanlarına eşlenen etiketler. Örnek: kitap → yazar, puan, durum';

  @override
  String get supertagsEmpty => 'Henüz supertag şeması tanımlı değil.';

  @override
  String get supertagsClear => 'Tümünü temizle';

  @override
  String get supertagsAdd => 'Ekle / güncelle';

  @override
  String get supertagTagLabel => 'Etiket';

  @override
  String get supertagTagHint => 'kitap';

  @override
  String get supertagFieldsLabel => 'Alanlar (virgülle)';

  @override
  String get supertagFieldsHint => 'yazar, puan, durum';

  @override
  String get supertagAddField => 'Alanı ekle';

  @override
  String get smartFoldersTitle => 'Akıllı klasörler';

  @override
  String readingTimeShort(Object minutes) {
    return '$minutes dk okuma';
  }

  @override
  String get sketchTitle => 'Eskiz';

  @override
  String get sketchDesc =>
      'Saf Flutter diyagram tahtası; .excalidraw uyumlu, SVG dışa aktarım.';

  @override
  String get sketchAddBox => 'Kutu';

  @override
  String get sketchAddEllipse => 'Elips';

  @override
  String get sketchAddText => 'Metin';

  @override
  String get sketchConnect => 'Bağla';

  @override
  String get sketchExportSvg => 'SVG indir';

  @override
  String sketchExported(Object name) {
    return '$name dışa aktarıldı';
  }

  @override
  String get sketchEditLabel => 'Etiketi düzenle';

  @override
  String get canvasTidyUp => 'Düzenle';

  @override
  String get canvasOpenBoard => 'Canvas\'ı aç';

  @override
  String get pdfHighlightSendToCanvas => 'Canvas\'a ekle';

  @override
  String pdfHighlightAddedToCanvas(Object name) {
    return '$name dosyasına eklendi';
  }

  @override
  String get homeTitle => 'Ana Sayfa';

  @override
  String get homeModuleDesc =>
      'Isı haritası, takvim, RSS öne çıkanlar ve hızlı yakalamalı özelleştirilebilir çalışma masası.';

  @override
  String get homeEdit => 'Düzenle';

  @override
  String get homeDone => 'Bitti';

  @override
  String get homeDailyNote => 'Günlük not';

  @override
  String get homeNewNote => 'Hızlı not';

  @override
  String get homeAddWidget => 'Widget ekle';

  @override
  String get homeResetLayout => 'Varsayılana dön';

  @override
  String get homeEditHint =>
      'Sıralamak için tutamaçtan sürükle · genişlet, gizle veya kaldır';

  @override
  String get homeAddWidgetCore => 'Çekirdek widget\'lar';

  @override
  String get homeAddWidgetModules => 'Modüller ve eklentiler';

  @override
  String get homeEmptyTitle => 'Ana sayfan boş';

  @override
  String get homeEmptyBody => 'Çalışma masanı kurmak için widget ekle.';

  @override
  String get homeHiddenBadge => 'Gizli';

  @override
  String get homeWidgetDrag => 'Sıralamak için sürükle';

  @override
  String get homeWidgetSpan => 'Genişlik';

  @override
  String homeWidgetSpanLabel(Object span) {
    return '$span sütun';
  }

  @override
  String get homeWidgetSettings => 'Widget ayarları';

  @override
  String get homeWidgetSettingsDone => 'Kapat';

  @override
  String get homeRemoveWidget => 'Widget\'ı kaldır';

  @override
  String get homeHideWidget => 'Widget\'ı gizle';

  @override
  String get homeShowWidget => 'Widget\'ı göster';

  @override
  String get homeHeatmapTitle => 'Not alma ısı haritası';

  @override
  String get homeHeatmapDesc => 'Seriler ve günlük notlarla yazma aktivitesi.';

  @override
  String get homeHeatmapSettingsWeeks => 'Gösterilecek hafta';

  @override
  String get homeHeatmapStreakLabel => 'Seri';

  @override
  String get homeHeatmapActiveLabel => 'Aktif gün';

  @override
  String get homeHeatmapWeekLabel => 'Bu hafta';

  @override
  String homeHeatmapDaysValue(Object count) {
    return '$count gün';
  }

  @override
  String homeHeatmapTooltip(Object count, Object date) {
    return '$date · $count not';
  }

  @override
  String get homeHeatmapNoActivity => 'Bu gün için kayıt yok.';

  @override
  String homeHeatmapNotesTitle(Object count) {
    return '$count not';
  }

  @override
  String homeHeatmapWords(Object words) {
    return '$words kelime';
  }

  @override
  String get homeCalendarTitle => 'Takvim';

  @override
  String get homeCalendarDesc =>
      'Günlük notlar, görevler ve tarihli notlarla mini aylık takvim.';

  @override
  String get homeCalendarPrevMonth => 'Önceki ay';

  @override
  String get homeCalendarToday => 'Bugün';

  @override
  String get homeCalendarNextMonth => 'Sonraki ay';

  @override
  String homeCalendarDayTooltip(Object date) {
    return '$date tarihini takvimde aç';
  }

  @override
  String get homeRecentTitle => 'Son notlar ve yer imleri';

  @override
  String get homeRecentDesc => 'Kaldığın yerden devam et veya yer imi aç.';

  @override
  String get homeLimitSetting => 'Öğe sayısı';

  @override
  String get homeRecentTabRecent => 'Son';

  @override
  String get homeRecentTabBookmarks => 'Yer imleri';

  @override
  String get homeRecentEmpty => 'Henüz not yok.';

  @override
  String get homeBookmarksEmpty => 'Henüz yer imi yok.';

  @override
  String get homeRssTitle => 'RSS öne çıkanlar';

  @override
  String get homeRssDesc => 'Yıldızlı veya okunmamış son RSS başlıkları.';

  @override
  String get homeRssEmpty => 'Henüz akış veya başlık yok.';

  @override
  String get homeRssOpen => 'RSS\'i aç';

  @override
  String get homeCaptureTitle => 'Hızlı yakalama';

  @override
  String get homeCaptureDesc =>
      'Ana sayfadan ayrılmadan Inbox veya günlük nota bir düşünce ekle.';

  @override
  String get homeCaptureHint => 'Hızlıca bir şey yakala…';

  @override
  String get homeCaptureSubmit => 'Yakalamayı kaydet';

  @override
  String get homeCaptureTarget => 'Hedef';

  @override
  String get homeCaptureTargetInbox => 'Inbox notu';

  @override
  String get homeCaptureTargetDaily => 'Günlük not';

  @override
  String get homeCaptureSavedInbox => 'Inbox\'a kaydedildi';

  @override
  String get homeCaptureSavedDaily => 'Günlük nota kaydedildi';

  @override
  String get homeTasksTitle => 'Açık görevler';

  @override
  String get homeTasksDesc => 'Kasadaki açık [ ] görevleri; buradan tamamla.';

  @override
  String get homeTasksEmpty => 'Açık görev yok.';

  @override
  String get homeVaultHealthTitle => 'Kasa nabzı';

  @override
  String get homeVaultHealthDesc =>
      'Not sayısı, kırık bağlantı ve yetim notlar bir bakışta.';

  @override
  String get homeVaultHealthNotes => 'Not';

  @override
  String get homeVaultHealthBroken => 'Kırık bağlantı';

  @override
  String get homeVaultHealthOrphans => 'Yetim not';

  @override
  String get homeVaultHealthOpen => 'Kasa sağlığını aç';

  @override
  String get homeConceptTitle => 'Günün kavramı';

  @override
  String get homeConceptDesc =>
      'Bugünün kasasından bağlantılı bir kavram; graf ve tekrar kısayollarıyla.';

  @override
  String get homeConceptEmpty => 'Öne çıkarılacak bağlantılı kavram yok.';

  @override
  String get homeConceptGraph => 'Odak grafı';

  @override
  String get homeConceptRecall => 'Active Recall';

  @override
  String homeConceptLinks(Object count) {
    return '$count bağlantı';
  }

  @override
  String get homeConceptBasis => 'dayanak';

  @override
  String get homeConceptException => 'istisna';

  @override
  String get settingsOpenHomeOnStartup => 'Açılışta Ana Sayfayı aç';

  @override
  String get settingsOpenHomeOnStartupDesc =>
      'Yeni yerel kasaları not yerine Ana Sayfa ile aç.';

  @override
  String get settingsHomeForNewTab => 'Yeni sekmede Ana Sayfa';

  @override
  String get settingsHomeForNewTabDesc =>
      'Yeni sekme düğmesi Ana Sayfayı açar.';

  @override
  String get dictionaryLookupAction => 'Sözlükte ara';

  @override
  String get dictionarySearchHint => 'Bir sözcük ara';

  @override
  String get dictionaryNotFound => 'Sözlükte bulunamadı.';

  @override
  String dictionaryNotFoundFor(String word) {
    return '“$word” sözlükte bulunamadı.';
  }

  @override
  String get dictionaryPosNoun => 'isim';

  @override
  String get dictionaryPosVerb => 'fiil';

  @override
  String get dictionaryPosAdjective => 'sıfat';

  @override
  String get dictionaryPosAdverb => 'zarf';

  @override
  String get dictionarySynonyms => 'Eş anlamlılar';

  @override
  String get moduleDictionaryName => 'Sözlük';

  @override
  String get moduleDictionaryDesc =>
      'Seçili sözcükler için çevrimdışı İngilizce sözlük';

  @override
  String get selectionAddLink => 'Bağlantı ekle';

  @override
  String get selectionAddExternalLink => 'Harici bağlantı ekle';

  @override
  String get selectionSearchVault => 'Seçili metni kasada ara';

  @override
  String get selectionPastePlain => 'Düz metin olarak yapıştır';

  @override
  String get selectionSuggestLinked => 'Bağlantılı not öner';

  @override
  String get selectionHeadingMenu => 'Başlık';

  @override
  String get selectionFormatMenu => 'Biçim';

  @override
  String get selectionInsertMenu => 'Ekle';

  @override
  String get selectionHeadingNormal => 'Normal metin';

  @override
  String get selectionFormatBold => 'Kalın';

  @override
  String get selectionFormatItalic => 'İtalik';

  @override
  String get selectionFormatStrike => 'Üstü çizili';

  @override
  String get selectionFormatCode => 'Satır içi kod';

  @override
  String get selectionFormatQuote => 'Alıntı';

  @override
  String get selectionFormatBulletList => 'Madde listesi';

  @override
  String get selectionFormatNumberedList => 'Numaralı liste';

  @override
  String get selectionFormatTaskList => 'Görev listesi';

  @override
  String get selectionInsertCallout => 'Callout';

  @override
  String get selectionInsertMath => 'Matematik bloğu';

  @override
  String get selectionInsertTable => 'Tablo';

  @override
  String get selectionInsertCodeBlock => 'Kod bloğu';

  @override
  String get selectionInsertDivider => 'Ayırıcı';

  @override
  String get selectionSourceNotFound => 'Seçim not kaynağıyla eşleştirilemedi.';

  @override
  String get linkNoteDialogTitle => 'Nota bağlantı ver';

  @override
  String get linkNoteDialogLabel => 'Not adı';

  @override
  String get externalLinkDialogTitle => 'Harici bağlantı ekle';

  @override
  String get externalLinkUrlLabel => 'URL';

  @override
  String get linkedNoteSuggestionsTitle => 'Önerilen bağlantılı notlar';

  @override
  String get linkedNoteNoSuggestions => 'Eşleşen not bulunamadı.';

  @override
  String get vaultSwitcherTooltip => 'Kasa değiştir';

  @override
  String get vaultRecent => 'Son kasalar';

  @override
  String statusCharacters(Object count) {
    return '$count karakter';
  }

  @override
  String get fileStatsTitle => 'Dosya istatistikleri';

  @override
  String get fileStatsWords => 'Kelime';

  @override
  String get fileStatsCharacters => 'Karakter';

  @override
  String get fileStatsReadingTime => 'Okuma süresi';

  @override
  String get fileStatsSize => 'Dosya boyutu';

  @override
  String get fileStatsCreated => 'Oluşturulma';

  @override
  String get fileStatsModified => 'Değiştirilme';

  @override
  String get fileStatsBacklinks => 'Geri bağlantılar';

  @override
  String get fileStatsOutgoing => 'Giden bağlantılar';

  @override
  String get fileStatsPath => 'Yol';

  @override
  String fileStatsReadingMinutes(Object minutes) {
    return '$minutes dk';
  }

  @override
  String get tabMenuOptions => 'Sekme seçenekleri';

  @override
  String get tabMenuBookmarkTabs => 'Sekmeleri yer imlerine ekle…';

  @override
  String get noteMenuChangeIcon => 'Not simgesini değiştir';

  @override
  String get copyRelativePath => 'Göreli yolu kopyala';

  @override
  String get copyAbsolutePath => 'Mutlak yolu kopyala';

  @override
  String get openInLocalGraph => 'Bağlantılı görünümde aç';

  @override
  String get showInExplorer => 'Gezginde göster';

  @override
  String get noteIconPickerTitle => 'Not simgesi seç';

  @override
  String get noteIconClear => 'Simgeyi kaldır';

  @override
  String get noteIconCustomHint => 'Emoji veya kısa metin';

  @override
  String get noteIconApply => 'Uygula';

  @override
  String get externalLinkTextLabel => 'Bağlantı metni';

  @override
  String settingsModuleContributions(int commands, int views) {
    return '$commands komut · $views görünüm';
  }

  @override
  String get settingsModuleSettings => 'Modül ayarları';

  @override
  String get settingsModuleCommands => 'Komutlar ve kısayollar';

  @override
  String settingsModuleCommandsFor(String name) {
    return 'Komutlar ve kısayollar · $name';
  }

  @override
  String get settingsOpenInHotkeys => 'Kısayollarda aç';

  @override
  String get pluginSafeMode => 'Güvenli mod';

  @override
  String get pluginSafeModeDesc =>
      'Siz kapatana kadar tüm topluluk eklentilerini devre dışı bırakır.';

  @override
  String get pluginSafeModeEnabled =>
      'Güvenli mod açık — topluluk eklentileri devre dışı.';

  @override
  String get pluginEnableSafeMode => 'Güvenli modu aç';

  @override
  String get pluginAutoUpdateCheck => 'Yerleşik eklentileri otomatik güncelle';

  @override
  String get pluginUpdateAvailable => 'Güncelleme var';

  @override
  String get pluginUpdate => 'Güncelle';

  @override
  String pluginUpdated(String name, String version) {
    return 'Eklenti güncellendi: $name $version';
  }

  @override
  String get pluginDetails => 'Ayrıntılar';

  @override
  String get pluginDetailsTitle => 'Eklenti ayrıntıları';

  @override
  String get pluginDataFolder => 'Veri klasörü';

  @override
  String get pluginViewLogs => 'Kayıtları gör';

  @override
  String get pluginNoLogs => 'Henüz kayıt yok';

  @override
  String get pluginRetry => 'Yeniden dene';

  @override
  String get pluginMoreActions => 'Eklenti işlemleri';

  @override
  String get pluginDetailId => 'Kimlik';

  @override
  String get pluginDetailAuthor => 'Yazar';

  @override
  String get pluginDetailStatus => 'Durum';

  @override
  String get pluginDetailApiVersion => 'API sürümü';

  @override
  String get pluginDetailKeybindings => 'Kısayollar';

  @override
  String get pluginDetailCodeBlocks => 'Kod blokları';

  @override
  String get pluginCatalogInstalled => 'Yüklü';

  @override
  String get mermaidDiagramTitle => 'Mermaid diyagramı';

  @override
  String get mermaidRenderError => 'Mermaid diyagramı çizilemedi';

  @override
  String get mermaidUnsupported => 'Bu diyagram türü henüz desteklenmiyor.';

  @override
  String get mermaidShowSource => 'Kaynağı göster';

  @override
  String get mermaidHideSource => 'Kaynağı gizle';

  @override
  String get mermaidResetZoom => 'Yakınlaştırmayı sıfırla';

  @override
  String get mermaidFullscreen => 'Tam ekran';

  @override
  String get mermaidExitFullscreen => 'Tam ekrandan çık';

  @override
  String get mermaidEditSource => 'Kaynağı düzenle';

  @override
  String get mermaidCopySvg => 'SVG kopyala';

  @override
  String get mermaidCopySvgDone => 'SVG panoya kopyalandı';

  @override
  String get mermaidExportSvg => 'SVG dışa aktar';

  @override
  String get mermaidExportPng => 'PNG dışa aktar';

  @override
  String get mermaidExportSketch => 'Sketch\'e aktar';

  @override
  String mermaidExported(String name) {
    return 'Dışa aktarıldı: $name';
  }

  @override
  String get mermaidExportFailed => 'Diyagram dışa aktarılamadı';

  @override
  String get slashMermaid => 'Mermaid diyagramı';

  @override
  String get settingsModuleNoSettings => 'Ayar yok';

  @override
  String get settingsGraphAmbientMotion => 'Grafikte hafif hareket';

  @override
  String get settingsGraphAmbientMotionDesc =>
      'Genel grafik düğümlerinde hafif salınım. Boşta GPU/CPU uyanmasını önlemek için varsayılan kapalı.';

  @override
  String get settingsInlineBacklinks =>
      'Geri bağlantıları notun altında göster';

  @override
  String get settingsInlineBacklinksDesc =>
      'Okuma görünümünün sonunda katlanabilir geri bağlantılar bölümü göster.';

  @override
  String get moduleRandomName => 'Rastgele not';

  @override
  String get moduleRandomDesc => 'Geçerli kasadan rastgele bir not açar.';

  @override
  String get commandRandomNote => 'Rastgele not aç';

  @override
  String get panelFootnotes => 'Dipnotlar';

  @override
  String get splitNoteCommand => 'Notu ikiye böl…';

  @override
  String get splitNoteTitle => 'Notu ikiye böl';

  @override
  String get splitAtCursor => 'İmleçten';

  @override
  String get splitAtHeadingHint => 'Bölme noktasını seç';

  @override
  String get splitNoTargets =>
      'Bölmek için imleci yerleştir veya bir başlık ekle.';

  @override
  String get splitEmptyAfter => 'Bölme noktasından sonra içerik yok.';

  @override
  String splitSuccess(String title) {
    return '[[$title]] notuna bölündü';
  }

  @override
  String get openSlidesCommand => 'Sunumu başlat';

  @override
  String get slidesTitle => 'Sunum';

  @override
  String get slidesNoSlides =>
      'Sunum sayfası bulunamadı. Sayfaları --- ile ayırın.';

  @override
  String get slidesPrev => 'Önceki sayfa';

  @override
  String get slidesNext => 'Sonraki sayfa';

  @override
  String slidesCounter(int current, int total) {
    return '$current / $total';
  }

  @override
  String get uniqueNoteCommand => 'Benzersiz not oluştur';

  @override
  String get uniqueNoteGroup => 'Benzersiz not';

  @override
  String get uniqueNoteDesc =>
      'YYYYMMDDHHmm başlıklı Zettelkasten tarzı not ve isteğe bağlı şablon oluşturur.';

  @override
  String get uniqueNoteDialogTitle => 'Benzersiz not';

  @override
  String get uniqueNoteTemplate => 'Şablon';

  @override
  String get uniqueNoteBlankTemplate => 'Boş';

  @override
  String get pluginNotInstalled => 'Yüklü değil';

  @override
  String get pluginExperimental => 'Deneysel';

  @override
  String get collapseSection => 'Bölümü daralt';

  @override
  String get expandSection => 'Bölümü genişlet';

  @override
  String get calendarTitle => 'Takvim';

  @override
  String get calendarModuleDesc =>
      'Notlar, görevler ve takvim abonelikleri için tam ekran ay, hafta ve gündem görünümü.';

  @override
  String get calendarViewMonth => 'Ay';

  @override
  String get calendarViewWeek => 'Hafta';

  @override
  String get calendarViewAgenda => 'Gündem';

  @override
  String get calendarPrevious => 'Önceki';

  @override
  String get calendarNext => 'Sonraki';

  @override
  String get calendarToday => 'Bugün';

  @override
  String get calendarAdd => 'Kayıt ekle';

  @override
  String get calendarQuickAddTitle => 'Yeni takvim kaydı';

  @override
  String get calendarQuickAddTask => 'Görev';

  @override
  String get calendarQuickAddNote => 'Not';

  @override
  String get calendarQuickAddTitleLabel => 'Başlık';

  @override
  String get calendarQuickAddTime => 'Saat (SS:DD, isteğe bağlı)';

  @override
  String get calendarQuickAddType => 'Şablon';

  @override
  String get calendarTemplateNote => 'Not';

  @override
  String get calendarTemplateLecture => 'Ders';

  @override
  String get calendarTemplateMeeting => 'Toplantı';

  @override
  String get calendarTemplateExam => 'Sınav';

  @override
  String get calendarQuickAddSave => 'Ekle';

  @override
  String get calendarQuickAddTaskAdded => 'Görev günlük nota eklendi';

  @override
  String get calendarQuickAddNoteCreated => 'Bağlam notu oluşturuldu';

  @override
  String get calendarDailyNote => 'Günlük not';

  @override
  String get calendarOpenDailyNote => 'Günlük notu aç';

  @override
  String get calendarNoEvents => 'Bu gün için kayıt yok.';

  @override
  String get calendarAgendaEmpty => 'Yaklaşan kayıt yok.';

  @override
  String get calendarAllDay => 'Tüm gün';

  @override
  String get calendarTaskSource => 'Görev';

  @override
  String get calendarFrontmatterSource => 'Not alanı';

  @override
  String get calendarExternalSource => 'Abonelik';

  @override
  String get calendarCompleteTask => 'Görevi tamamlandı işaretle';

  @override
  String get calendarRescheduleHint => 'Başka güne sürükleyerek yeniden planla';

  @override
  String get calendarSources => 'Takvim kaynakları';

  @override
  String get calendarSubscriptions => 'Abonelikler (.ics)';

  @override
  String get calendarAddSubscription => 'Abonelik ekle';

  @override
  String get calendarSubscriptionName => 'Ad';

  @override
  String get calendarSubscriptionUrl => 'ICS URL';

  @override
  String get calendarSubscriptionRefresh => 'Yenile';

  @override
  String get calendarSubscriptionRemove => 'Kaldır';

  @override
  String get calendarSubscriptionEmpty => 'Henüz dış takvim aboneliği yok.';

  @override
  String get calendarSubscriptionRealVaultHint =>
      'Abonelikler kasanın .locus/calendar klasöründe saklanır.';

  @override
  String get calendarSubscriptionRefreshAll => 'Tümünü yenile';

  @override
  String get calendarSubscriptionInvalidUrl =>
      'Geçerli bir http(s) adresi girin';

  @override
  String get calendarSubscriptionAdded => 'Abonelik eklendi';

  @override
  String get calendarSubscriptionRemoved => 'Abonelik kaldırıldı';

  @override
  String calendarSubscriptionRefreshed(Object count) {
    return 'Yenilendi: $count etkinlik';
  }

  @override
  String calendarSubscriptionRefreshError(Object message) {
    return 'Yenilenemedi: $message';
  }

  @override
  String get calendarExportIcs => '.ics dışa aktar';

  @override
  String calendarExportDone(Object path) {
    return '$path konumuna aktarıldı';
  }

  @override
  String get calendarExportFailed => 'Takvim dışa aktarılamadı';

  @override
  String get calendarEventDialogCreateNote => 'Not oluştur';

  @override
  String get calendarEventDialogLocation => 'Konum';

  @override
  String get calendarEventDialogCalendar => 'Takvim';

  @override
  String get calendarMoveFailed => 'Kayıt taşınamadı';

  @override
  String get calendarCompleteFailed => 'Görev tamamlanamadı';

  @override
  String get calendarSelectedDay => 'Seçili gün';

  @override
  String get calendarNoSourcesHint =>
      'Yerel notlar, görevler ve tarihli alanlar her zaman dahildir.';

  @override
  String get settingsAi => 'AI erişimi';

  @override
  String get settingsAiDesc =>
      'Harici AI istemcilerinin kasayı okuyup sizin denetiminizde değişiklik önerebildiği ya da uygulayabildiği yerel MCP köprüsü.';

  @override
  String get mcpEnable => 'AI erişimini aç (MCP)';

  @override
  String get mcpEnableDesc =>
      'Ana anahtar. Kapalıyken yerel köprü soketi kapanır ve hiçbir istemci bağlanamaz.';

  @override
  String get mcpStatusRunning => 'Köprü çalışıyor';

  @override
  String get mcpStatusStopped => 'Köprü kapalı';

  @override
  String mcpEndpointLabel(String path) {
    return 'Uç nokta: $path';
  }

  @override
  String get mcpDefaultModeHint =>
      'Yeni istemciler her zaman Öneren moduyla başlar: okuyabilir ve değişiklik önerebilir; her yazma sizin onayınızı bekler.';

  @override
  String get mcpClients => 'Onaylı istemciler';

  @override
  String get mcpNoClients => 'Henüz onaylı AI istemcisi yok.';

  @override
  String get mcpClientName => 'İstemci adı';

  @override
  String get mcpAddClient => 'İstemci ekle';

  @override
  String get mcpRevoke => 'İptal et';

  @override
  String get mcpUnrevoke => 'Yeniden aç';

  @override
  String get mcpRemove => 'Kaldır';

  @override
  String get mcpRevoked => 'İptal edildi';

  @override
  String get mcpModeReader => 'Okuyucu';

  @override
  String get mcpModeProposer => 'Öneren';

  @override
  String get mcpModeWriter => 'Yazan';

  @override
  String get mcpModeReaderDesc =>
      'Notlara, aramaya ve graf ilişkilerine salt-okunur erişim.';

  @override
  String get mcpModeProposerDesc =>
      'Okuyabilir ve düzenleme önerebilir; her değişiklik Locus\'ta onayınızı bekler.';

  @override
  String get mcpModeWriterDesc =>
      'Notları doğrudan yazabilir, yeniden adlandırabilir ve çöpe taşıyabilir; snapshot ve geri alma vardır.';

  @override
  String get mcpWriteScope => 'Yazma kapsamı klasörleri';

  @override
  String get mcpWriteScopeHint =>
      'Virgülle ayrılmış kasa klasörleri (örnek: Inbox, Ders). Boş bırakılırsa tüm kasa.';

  @override
  String get mcpPendingConnections => 'Bekleyen bağlantı istekleri';

  @override
  String get mcpNoPendingConnections => 'Bekleyen bağlantı isteği yok.';

  @override
  String mcpPendingConnectionItem(String name) {
    return '$name erişim istiyor';
  }

  @override
  String get mcpApprove => 'Onayla';

  @override
  String get mcpReject => 'Reddet';

  @override
  String get mcpProposals => 'Bekleyen düzenleme önerileri';

  @override
  String get mcpNoProposals => 'Bekleyen öneri yok.';

  @override
  String get mcpAccept => 'Kabul et';

  @override
  String mcpProposalBy(String name) {
    return 'Öneren: $name';
  }

  @override
  String get mcpResolvedProposals => 'Sonuçlanan öneriler';

  @override
  String get mcpProposalAccepted => 'Kabul edildi';

  @override
  String get mcpProposalRejected => 'Reddedildi';

  @override
  String get mcpProposalFailed => 'Başarısız';

  @override
  String get mcpProposalKindEdit => 'Düzenleme';

  @override
  String get mcpProposalKindCreate => 'Not oluşturma';

  @override
  String get mcpProposalKindAppend => 'Ekleme';

  @override
  String get mcpProposalKindRename => 'Yeniden adlandırma / taşıma';

  @override
  String get mcpProposalKindTrash => 'Çöpe taşıma';

  @override
  String get mcpAuditLog => 'AI etkinliği';

  @override
  String get mcpNoAudit => 'Henüz AI etkinliği yok.';

  @override
  String get mcpUndo => 'Geri al';

  @override
  String get mcpUndoFailed => 'Bu işlem geri alınamadı';

  @override
  String get mcpAttentionConnection =>
      'Bir AI istemcisi Locus\'a bağlanmak istiyor.';

  @override
  String get mcpAttentionProposal =>
      'Bir AI düzenleme önerisi onayınızı bekliyor.';

  @override
  String get mcpOpenSettings => 'AI ayarlarını aç';

  @override
  String get mcpShimTitle => 'AI istemcisi bağla';

  @override
  String get mcpShimHint =>
      'Bu komutu AI istemcinizde yerel stdio MCP sunucusu olarak ekleyin. Locus bu kasa açıkken çalışıyor olmalı:';

  @override
  String mcpShimCommand(String path) {
    return 'locus-mcp --vault $path';
  }

  @override
  String get mcpCopyCommand => 'Komutu kopyala';

  @override
  String get mcpCopied => 'Kopyalandı';

  @override
  String get mcpTokenTitle => 'İstemci token\'ı oluşturuldu';

  @override
  String get mcpTokenBody =>
      'Bu token\'ı şimdi kopyalayın; yalnızca bir kez gösterilir. Stdio köprüsü ilk onaylı bağlantıdan sonra onu kendisi saklar.';

  @override
  String get mcpSaveFailed => 'AI erişim ayarları güncellenemedi';

  @override
  String get mcpScopeWholeVault => 'Tüm kasa';

  @override
  String mcpScopeFolders(String folders) {
    return 'Yazma kapsamı: $folders';
  }

  @override
  String get mcpNoActiveEditor => 'Etkin not düzenleyicisi yok';

  @override
  String get largeNoteSourceBanner =>
      'Büyük not akıcı yazım için Kaynak modunda açıldı.';

  @override
  String get largeNoteEnableLive => 'Canlı Önizlemeyi aç';

  @override
  String get noteConflictTitle => 'Not diskte değişti';

  @override
  String get noteConflictAutoMergeReady =>
      'Değişiklikler çakışmıyor; otomatik birleştirilebilir.';

  @override
  String noteConflictCount(int count) {
    return '$count çakışan bölüm bulundu.';
  }

  @override
  String get noteConflictAutoMerge => 'Otomatik birleştir';

  @override
  String get noteConflictMergeWithMarkers => 'İşaretçilerle birleştir';

  @override
  String get noteConflictViewDiff => 'Farkı gör';

  @override
  String get noteConflictHideDiff => 'Farkı gizle';

  @override
  String get noteConflictLocalLabel => 'Yerel (senin sürümün)';

  @override
  String get noteConflictExternalLabel => 'Harici (diskteki)';

  @override
  String get splitLivePreviewBadge => 'Canlı önizleme';

  @override
  String get splitScrollSyncOn => 'Kaydırma senkronu açık';

  @override
  String get splitScrollSyncOff => 'Kaydırma senkronu kapalı';
}
