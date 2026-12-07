// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Turkish (`tr`).
class AppLocalizationsTr extends AppLocalizations {
  AppLocalizationsTr([String locale = 'tr']) : super(locale);

  @override
  String get appTitle => 'Graphink';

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
  String get checkingUpdates => 'Güncellemeler kontrol ediliyor…';

  @override
  String updateVersionAvailable(String tag) {
    return 'Graphink $tag sürümü hazır';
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
}
