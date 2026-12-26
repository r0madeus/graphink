---
{
  "kind": "fact",
  "project": "baglamsal-graf",
  "visibility": "internal",
  "title": "Graphink — Obsidian Seviyesi UI/UX Eşdeğerliği Planı"
}
---
# Graphink — Obsidian Seviyesi UI/UX Eşdeğerliği Planı

- Tarih: 2026-12-26
- Durum: Araştırma tamamlandı, plan Melih onayı bekliyor (Plan modu; kod değişikliği yapılmadı)
- Hedef: Graphink'in arayüz ve etkileşim deneyimini Obsidian'ın günlük kullanım deneyimine **davranış, düzen, akış seviyesinde eşdeğer** hale getirmek; görsel kabuk ise Graphink/Neomodern'in kendi tasarım dilini korur.
- Melih kararları (2026-12-26): Obsidian eklenti/tema ikili uyumu gerekmez (Graphink kendi güvenli eklenti API'siyle ilerler); varsayılan görünüm Neomodern'de kullandığımız **Keskin Kontrastlı Araç (Monokrom + REC)** tasarım diline yakın olur; Canvas/Bases ilk sürümde yoktur (ileri sürüm); editör motoru U0 spike sonucuna göre netleşir; bahsedilen ekstra özellikler (pop-out, widget/Quick Settings, Quick Capture vb.) ilk sürümde zorunlu değildir.
- Kapsam notu: Bu plan, önceki "graf-merkezli / hafif okuma çekmecesi" UI kararlarının bu alanda **geçersiz** sayıldığını kabul eder. Graphink'in veri/çekirdek değerleri (Rust çekirdek, Obsidian uyumlu Markdown/Properties, tipli ilişkiler, Lens/Recall, sandbox eklenti host'u, düşük RAM hedefi) ve görsel dili korunur; Obsidian'ın not-merkezli çalışma alanı Neomodern tasarım öğeleriyle yeniden kurulur.
- Plan dosyası notu: Plan modu gereği yalnız bu dosyaya yazıldı. Uygulama moduna geçilince bu plan `projects/baglamsal-graf/` altına da kopyalanıp beyne (`beyin.py`) kaydedilmeli.

---

## 0. Yönetici özeti

Graphink şu anda **graf-kanvası merkezli, yüzen hap butonlu, modal overlay ağırlıklı** bir kabuğa sahip; not düzenleme kaynak-vurgulu `TextField` tabanlı, arama/ayarlar/paneller modal pencerelerde, tema yalnız koyu monokrom. Obsidian ise **not-merkezli, sekmeli/çoklu bölmeli çalışma alanı**, kalıcı sol/sağ kenar çubukları, komut paleti + kısayol sistemi, Live Preview editörü, yapılandırılmış Properties, bağlantı/embed/callout zenginliği, güçlü arama operatörleri, tema/CSS değişkenleri ve özenli mobil navigasyon üzerine kurulu.

Bu plan iki şeyi birlikte hedefler:

1. **Kabuk ve akış eşdeğerliği:** Obsidian'ın workspace hiyerarşisi, sekmeler, bölmeler, kenar çubukları, dosya gezgini, komut paleti, hızlı geçiş, arama, ayarlar, kısayollar, sayfa önizleme, mobil navigasyon ve ayar merkezi.
2. **Editör ve okuma eşdeğerliği:** Live Preview / Source / Reading görünümleri, Properties editörü, `[[wikilink]]`/`![[embed]]`/callout/tablo/görev/kod blokları, bul-değiştir, katlama, otomatik tamamlama, sayfa geçmişi.

Önerilen yol: **Obsidian'ın Electron/DOM/CSS/JS eklenti ikili uyumluluğunu kopyalamak değil**, Flutter içinde Obsidian'ın ilk-parti deneyimini yeniden kurmak; düzeni/etkileşimi Obsidian'dan, görsel kabuğu Neomodern tasarım dilinden almak. Eklenti/tema modeli Graphink'in kendi güvenli API'siyle ilerler. Böylece deneyim eşdeğerliği düşük RAM hedefiyle çelişmeden kurulur.

Tahmini boyut: **İlk sürüm (UX Parity v1) = U0–U6 + U7 sertleştirme**; Canvas/Bases, gelişmiş mobil ekstralar, genişletilmiş eklenti API'leri ve tema ekosistemi ileri sürümlere bırakılır. Her faz ayrı commit/push ve CI yeşiliyle kapanır; 1.0 tag Melih onayına bağlıdır.

---

## 1. Araştırma: Obsidian deneyimi nasıl kuruluyor?

Araştırma resmî Obsidian Help deposunun 186 İngilizce dokümanı (`obsidianmd/obsidian-help`), Obsidian Developer Documentation (Workspace, Views, CSS variables, Editor extensions), Obsidian blogları (Live Preview, 1.0 theme migration), CodeMirror 6 dokümanları ve Flutter editör paketleri üzerinden yapıldı. Kaynak listesi Bölüm 8'dedir.

### 1.1 Zihinsel model ve bilgi mimarisi

- **Vault = diskteki bir klasör.** Notlar düz Markdown, ekler normal dosya, ayarlar `.obsidian/` altında. Vault listesi/`Vault switcher` ile birden çok kasa yönetilir.
- **Workspace = ağaç veri yapısı.** Kökte üç özel split vardır: `left`, `right`, `root`. İki tür ebeveyn düğüm vardır: `Split` (çocukları yatay/dikey sıralar) ve `Tabs` (aynı anda bir çocuğu gösterir). Yaprak (`Leaf`) bir görünüm tipi taşır (not, graf, arama, backlink, eklenti görünümü vb.).
- **Görünüm (View) = Leaf içeriği.** Her görünüm tipi kendi sekmesine/leaf'ine sahiptir; modüller ve eklentiler yeni görünüm tipleri kaydedebilir.
- **Kalıcılık:** Açık dosyalar, sekmeler, bölme oranları, kenar çubuğu genişlik/görünürlüğü ve ribbon düzeni `workspace.json` içinde kalıcıdır. Ayrıca adlandırılmış düzenler (Workspaces çekirdek eklentisi) kaydedilip yüklenebilir.
- **İlk açılış / kasa yönetimi:** İlk açılışta "Create new vault" veya "Open folder as vault" sunulur; mevcut kasada sol kenar çubuğunun altındaki **Vault profile** menüsünden "Manage vaults..." açılır; kasa oluşturma, yeniden adlandırma, taşıma, listeden kaldırma, kimlik kopyalama ve ayar taşıma vardır. Sandbox/help kasası keşif için sunulur.

### 1.2 Masaüstü çalışma alanı düzeni

- **Sol ribbon:** Dikey ikon şeridi; kenar çubuğu kapalıyken de görünür. İkonlar komutları çalıştırır, hover'da tooltip gösterir. Sıralama sürükle-bırakla değiştirilir; sağ tık ile gizlenir/öğeler kapatılır; yeni kasalarda varsayılan gizli olabilir.
- **Sol ve sağ kenar çubuğu:** Sekmeli görünüm gruplarıdır (dikey split destekler). Sol tarafta dosya gezgini, arama, yer imleri; sağ tarafta backlinks, giden bağlantılar, outline (içindekiler), etiketler, dosya özellikleri, tüm özellikler, yerel graf gibi görünümler. Kenar çubuğu sekmeleri yalnız ikon gösterir, hover'da başlık çıkar. Sekmeler sürüklenip başka gruba/ana alana taşınabilir. Kenar çubuğuna not sürüklenip sabitlenebilir; sabitlenmiş not yeni notlar açıldığında yerinde kalır; sabitlenmiş pane (backlinks gibi) odaklandığı nota kilitlenir.
- **Ana alan:** Sekme grupları yatay veya dikey bölünebilir; her grup kendi sekme çubuğunu taşır. Sekmeler sürüklenerek yeniden sıralanır, başka gruba taşınır, kenara bırakılarak yeni grup açılır. Bölme kenarları hover'da vurgulanır ve sürüklenerek yeniden boyutlandırılır.
- **Sekmeler:** Tarayıcı benzeri; `Ctrl+T` yeni sekme, `Ctrl+W` kapat, `Ctrl+Tab`/`Ctrl+Shift+Tab` sıradaki/önceki, `Ctrl+1..9` belirli sekme, `Ctrl+Shift+T` son kapatılanı geri aç. Sekme sağ tık menüsü: Close, Split right/down, Pin/Unpin, Move to new window, Bookmark, Link with tab (lokal graf/outline/backlinks gibi bağlı görünüm). **Stacked tabs** (kaydırmalı not yığını) opsiyonel bir görünüm modudur. **Linked views** aktif nota bağlı ikinci bir görünümdür (ör. lokal graf veya outline aktif not değişince izler).
- **Not başlığı / More options:** Sekme başlık çubuğu (görünüm değiştirici, More options üç nokta). More options menüsü görünüme göre değişir: Read/Source, Open in new window, Rename, Move file to, Bookmark, Merge file with, Add file property, Export to PDF, Delete, Find in note, Copy path (Obsidian URL/vault/system), Open version history, Open linked view, Open in default app, Reveal in Filesystem, Reveal file in navigation. Mobilde benzer menü + Copy as Markdown + Share.
- **Kenar boşluğu menüsü:** Not kenarına sağ tıkla Readable line length, Line numbers, Inline title, Properties, Backlinks görünürlüğünü o not için geçici değiştirme.
- **Durum çubuğu:** Sağ altta ikon/metin öğeleri: backlink sayısı, editör görünüm modu (Read/Edit/Source göstergesi), kelime/karakter sayısı, sync/eklenti durumları. Bazıları tıklanabilir/komut açar.
- **Sürükle-bırak:** Sekmeler, dosyalar (çoklu seçim: Alt tık tek tek, Shift tık aralık), arama sonuçları, backlink/unlinked mention satırları, editördeki linkler; hedefler sekme başlığı (Alt ile herhangi bir yere bırakma), klasör (taşıma), editör (link/embed ekleme), bookmarks, kenar çubuğu. Dışarıdan HTML sürüklenince Markdown'a çevrilir; dosya sürüklenince varsayılan ek klasörüne kopyalanır + embed edilir (Ctrl/Option ile mutlak `file://` linki). Obsidian notunu dışarı sürükleyince `obsidian://` URL'si oluşur.

### 1.3 Editör mimarisi ve Live Preview sırrı

Obsidian editörü **CodeMirror 6 (CM6)** üzerinedir:

- Belge **tek bir Markdown kaynağıdır** (source of truth); CM6 sonlu durum + transaction + immutable state modeli kullanır.
- Markdown ayrıştırma **Lezer** artımlı ayrıştırıcı ile yapılır; Obsidian kendi wikilink/embed/callout/Dataview uzantılarını gramere ekler.
- **Live Preview**, ayrı bir WYSIWYG belge değildir; CM6 **decorations** katmanıdır:
  - Mark decoration: mevcut metne stil/öznitelik ekler (kalın, başlık boyutu, link rengi).
  - Widget decoration: belgeye DOM öğesi ekler (task checkbox, görsel, tablo, kod bloğu, callout başlığı gibi).
  - Replace decoration: belgenin bir aralığını gizler veya widget ile değiştirir. **Obsidian sözdizimi karakterlerini (`#`, `**`, `[[`, `]]`, `>` vb.) imleç/seçim o aralığa girmediğinde replace widget ile gizler; imleç girince ham kaynak görünür.** Bu yüzden "formatted text inline while hiding most syntax; cursor reveals source" davranışı oluşur.
  - Line decoration: satır düzeyinde arka plan/çizgi/numara vb.
- Decorations bir StateField veya ViewPlugin tarafından sağlanır; satır yüksekliğini etkileyen blok widget/replace decoration'ları doğrudan facet'ten gelmelidir.
- **Üç görünüm:** Reading view (Markdown sözdizimi yok, temiz okuma), Live Preview (Edit; biçimli, sözdizimi çoğu zaman gizli, imleçte açılır), Source mode (tüm sözdizimi görünür). `Ctrl+E` Reading↔Edit; durum çubuğu/tab title bar/More options ile geçiş; `Ctrl`+görünüm değiştirici aynı notu yan yana edit+read açar.
- **Yazma davranışları:** Otomatik parantez ve Markdown sözdizimi eşleme, akıllı listeler (Enter ile devam, girinti, çıkış), Tab/Shift+Tab girinti, başlık/liste katlama, satır numaraları, girinti kılavuzları, RTL, yazım denetimi, yapıştırılan HTML'i Markdown'a çevirme (`Ctrl+Shift+V` ham yapıştırma), Vim tuşları (opsiyonel), çoklu imleç, blok kopyalama/kesme, tablo düzenleme kısayolları.
- **Kaydetme:** Otomatik kayıt; dosya değişiklikleri dışarıdan gelince çakışma çözümü; dosya geçmişi/kurtarma (File recovery) periyodik snapshot + diff + restore/copy.
- **Bul/değiştir:** `Ctrl+F` bul, `Ctrl+H` bul-değiştir; aksan duyarsız arama; önceki/sonraki/find all/replace/replace all.
- **Link tamamlama:** `[[` yazınca not/alias/başlık/blok önerileri; `[[#` aynı not başlığı; `[[##` tüm kasadaki başlıklar; `[[^^` bloklar; seçili metin varken `[[` yazınca link sarmalama; alias seçilince `[[Hedef|Alias]]`; `Ctrl/Cmd+tık` yeni sekme (Source mode'da `Ctrl+Shift+tık`), `Ctrl+Alt+tık` yeni sekme grubu.
- **Properties:** Not başlığının üstünde yapılandırılmış satırlar (isim + değer + tip ikonu), `Ctrl+;` yeni özellik, tip seçici, tipler: Text, List, Number, Checkbox, Date, Date & time, Tags. Tip bir kez isim bazında tüm kasada geçerlidir. `tags`/`aliases`/`cssclasses` varsayılan; `tag`/`alias`/`cssclass` eski. Görünüm: Visible / Hidden / Source (ham YAML). Özelliklerde Markdown render edilmez, linkler `"[[...]]"` olarak quoted yazılır. `properties` view'ı dosya ve tüm kasa özelliklerini listeler; yeniden adlandırma globaldir.
- **Okuma görünümü zenginlikleri:** Başlık, liste, görev, tablo, kod bloğu (vurgulu), callout (20+ tip, katlanabilir, iç içe, özel CSS), vikilink, yerel görsel/PDF/ses/video/gömülü not embed'i, dipnot, matematik (LaTeX), query kod blokları.

### 1.4 Bağlantılar, embed, sayfa önizleme ve okuma

- **Internal link biçimleri:** `[[Not]]`, `[[Not|Alias]]`, `[[Not#Başlık]]`, `[[Not#^blok]]`, `[[Klasör/Not]]`; Markdown muadili `[Not](Not.md)`. Var olmayan nota link verilebilir (soluk gösterilir, tıklayınca oluşturulur). Wikilink ↔ Markdown link biçimi ayarlardan seçilir.
- **Aliases:** `aliases` property listesi; hızlı geçiş, link önerileri, backlinks unlinked mention ve `[[` tamamlamada kullanılır; alias linki `[[Gerçek Ad|Alias]]` olarak yazılır.
- **Embed:** `![[Not]]`, `![[Not#^blok]]`, `![[Not#Başlık]]`; görsel `![[img.png|640x480]]`, `#invert`, PDF `#page=3&height=400`, ses/video, canvas embed, query block, liste embed. Embed içeriği kaynak değişince güncellenir.
- **Page preview:** Dosya gezgini/arama/backlinks gibi yerlerde link/öğe hover'ında; editörde `Ctrl/Cmd` basılıyken hover'da sayfa önizleme popover'ı. Ayarı vardır.
- **Backlinks / Outgoing / Outline:** Backlinks iki katlanabilir bölüm: Linked mentions + Unlinked mentions; collapse results, show more context, sort, filter kutusu, sağ kenar sekmesi (aktif notu izler) veya notun altında gösterilebilir; belirli nota kilitlenebilir. Outgoing'de Links + Unlinked mentions (linke çevirme butonu). Outline başlıkları listeler, tıklayınca gider, sürükleyerek bölüm sırası değiştirir.

### 1.5 Keşif araçları

- **File explorer:** Yeni not/klasör, bağlam menüsü (yeni not/klasör/canvas/base, aç yeni sekme/sağda bölme/yeni pencere, duplicate, taşı, bookmark, merge, copy path, version history, varsayılan uygulamada aç, dosya yöneticisinde göster, rename, delete), çoklu seçim, sürükle-bırak taşıma, sıralama (isim/değiştirme/oluşturma artan-azalan), aktif dosyayı otomatik göster/scroll, tümünü aç/kapat, klasör içinde arama, kabul edilen dosya türleri/ekler, dışlanan dosyalar gizleme.
- **Search:** Kalıcı sol kenar görünümü (`Ctrl+Shift+F`); seçili metinle açılınca onu doldurur; boşken son aramalar. Gramer: bağımsız kelimeler (hepsi), `OR`, parantez, `-` negasyon, tırnaklı tam ifade, `/regex/`, aralık `[duration:<5]`. Operatörler: `file:`, `path:`, `content:`, `match-case:`, `ignore-case:`, `tag:`, `line:`, `block:`, `section:`, `task:`, `task-todo:`, `task-done:`; property sorguları `[prop]`, `[prop:value]`, `[prop:null]`, `[status:Draft OR Published]`. Sonuçlar dosya adı altında bağlam satırları/vurgularla gösterilir; sıralama (Relevance/Filename/Modified/Created asc-desc), match case düğmesi, Collapse results, Show more context, Explain search terms, Copy search results, Bookmark, embed `query` bloğu. Dışlanan dosyalar sonuçlarda yok. FTS indeksli hızlı arama.
- **Quick switcher:** `Ctrl+O`; isim/alias üzerinden fuzzy (harf sırası korunur), boşsa son notlar, Enter aç, `Shift+Enter` eşleşme olsa da tam adla yeni not oluştur, `Ctrl+Enter` yeni sekmede aç, sağ ok dosya menüsünü ara (rename/move vb.).
- **Command palette:** `Ctrl+P`; tüm komutlar, fuzzy ("scf" → Save current file), son kullanılanlar üstte (filtre başlayınca kısa komut önceliği), pinli komutlar (sağ tık/uzun bas → Pin), hotkey görünür ve "Go to hotkeys"; ayarlardan pin/unpin; komut başına çoklu kısayol atanabilir.
- **Tags view:** Tüm etiketler ve not sayıları; nested etiket ağacı/düz liste, sıralama isim/sıklık, tümünü aç/kapat, etikete tıkla arama, Ctrl+tık toggle, sağ tık ile global rename (alt etiketleriyle), sürükle-bırak ile nest/taşıma.
- **Properties view:** File properties + All properties; isim/sıklık sıralaması, tıkla property araması, sağ tık global rename.
- **Bookmarks:** Dosya/klasör/graf/arama/başlık/blok/link bookmark; grup oluşturma, sürükle-bırak sıralama, düzenleme, silme; çoklu dosya/sekme bookmark.
- **Other core plugins:** Daily notes, Templates (`{{title}}`, `{{date:fmt}}`, `{{time:fmt}}`, `{{content}}` vb.), Unique note creator, Random note, Note composer (merge/split/extract + link güncelleme + template), File recovery (snapshot, diff, restore/copy, retention), Word count, Footnotes view, Slash commands (`/` ile komut), Workspaces (düzen kaydet/yükle/sil), Graph view (global/local, filtre/grup/display/forces/animasyon, hover/click/right-click/klavye), Canvas, Bases, Web viewer, Audio recorder, Sync, Publish.
- **Workspaces:** Adlandırılmış düzen kaydet/yükle/sil; ribbon ve komut paletinden.

### 1.6 Görsel dil ve tema sistemi

Obsidian'ın görünümü **CSS değişkenleri** üzerinden yönetilir; tema yazarları neredeyse tüm arayüzü bu değişkenlerle değiştirebilir:

- **Temel renk rampası:** `--color-base-00`, `-05`, `-10`, `-20`, `-25`, `-30`, `-35`, `-40`, `-50`, `-60`, `-70`, `-100`; koyu temada `00=#1c1c1c`, `100=#dadada`; açık temada `00=#ffffff`, `100=#222222` arası nötr kademeler.
- **Vurgu rengi:** `--accent-h/s/l` (varsayılan H=258 S=88% L=66%) ve türevleri `--color-accent`, `--color-accent-1/2`; kullanıcı arayüzden değiştirebilir.
- **Semantik yüzeyler:** `--background-primary`, `--background-secondary`, `--background-modifier-border`, `--background-modifier-hover/active`, `--interactive-normal/accent`, `--text-normal/muted/faint/on-accent/error`, `--modal-background`, `--highlight-background`, `--callout-*`, `--color-red/orange/yellow/green/cyan/blue/purple/pink` (light/dark çiftleri).
- **Izgara ve tipografi:** 4px ana ızgara (`--size-4-1..18`) + seyrek 2px; UI fontları 12/13/15/20px (`--font-ui-smaller..large`), editör metni 16px (`--font-text-size`) ve `--line-height-normal: 1.5`; font aileleri interface/text/monospace ayrı seçilir; yazı boyutu `+/-`, Ctrl+scroll/pinch ile hızlı ayar.
- **Tema/renk şeması:** Light / Dark / Adapt to system; vurgu rengi; özel app ikonu; translucency (macOS); **Themes** (topluluk temaları, kur/güncelle/kaldır) ve **CSS snippets** (`.obsidian/snippets/*.css`, reload, toggle). Tema dosyaları `theme.css` içinde `.theme-dark`/`.theme-light` değişkenlerini geçersiz kılar; `app.css` içinde 400+ değişken vardır. Native mobile interface (Android 12+/iOS 26+) bu CSS değişkenlerini native kontrollerin rengi için okur.
- **İkonlar:** Lucide ikon seti (callout ikonları dahil). Obsidian'ın varsayılan görünümü: kompakt, düşük kontrastlı nötr yüzeyler, ince ayırıcılar, orta yuvarlaklık, mor vurgu; bizim mevcut "Keskin Kontrastlı Araç / Monokrom + REC" token'larından farklıdır.

### 1.7 Ayarlar, kısayollar ve çekirdek eklenti merkezi

Ayarlar modal/penceresinde sol kategoriler + sağ içerik:

- **General:** sürüm/güncelleme/changelog, dil, yardım, hesap/lisans (Graphink'te gerekmez), tarih/saat/hafta başı formatları, advanced startup/hardware acceleration.
- **Editor:** yeni sekme odaklanma, varsayılan görünüm (Read/Edit/Source), durum çubuğunda mod, inline title, readable line length, strict line breaks, Properties in document (Visible/Hidden/Source), fold heading, fold indent, line numbers, indentation guides, RTL, auto-pair brackets/Markdown, smart lists, indent tabs, paste HTML→Markdown, spellcheck dilleri, indent visual width, Vim keybindings.
- **Files and links:** yeni not varsayılan konumu (vault root / aynı klasör / belirli klasör), varsayılan şablon, ek varsayılan konumu, link biçimi (shortest/relative/absolute), otomatik link güncelleme, wikilink kullanımı, tüm dosya türlerini göster, silme onayı, çöp kutusu davranışı (system/.trash/permanent), excluded files, config klasörü override, URI callback izni, vault cache rebuild.
- **Appearance:** base color scheme, accent color, themes, fonts, font size, quick font size, CSS snippets, custom app icon, translucency.
- **Interface:** tab title bar, ribbon show/config, mobile native interface/full screen/floating navigation/navigation bar/editor toolbar/editor commands/pull-down command, zoom, native menus, window frame style, settings in new window.
- **Hotkeys:** komut listesi, arama, sadece atanmışları filtrele, `+` ile çoklu tuş atama, `x` ile kaldırma.
- **Core plugins:** her çekirdek eklenti için toggle, hotkey ikonu, ayar ikonu, arama.
- **Community plugins:** Restricted mode (güvenli mod), kurulu eklentiler, browse/install/update/uninstall, ayar/kısayol ikonları, eklenti başına toggle.
- **Mobile:** form factor'a göre aynı ayar ağacı içinde mobil bölümler.

Ayarlar mobilde uygulama üzerinde sheet olarak açılır.

### 1.8 Mobil deneyim (Obsidian'ın ayırt edici kısmı)

- **Header:** sol kenar çubuğu, More options, sağ kenar çubuğu.
- **Navigation bar (alt):** düzenlenmediğinde görünür; varsayılan butonlar: Tabs (tab switcher; uzun bas → yeni sekme/undo close/bookmark/close all), Quick switcher, Back/Forward geçmiş okları (yalnız geçmiş varsa; uzun bas → geçmiş listesi), New (not/base/canvas/Quick capture). Butonlar özelleştirilebilir (drag reorder/kaldır/komut ekle/default restore); taşanlar More menüsünde; New her zaman kalır.
- **Tabs (mobil):** tab switcher; sekme seç/sola-sağa kaydırarak kapat/uzun bas pin/options; navigasyon barında swipe ile önceki-sonraki sekme; tablette masaüstü gibi üstte.
- **Sidebar:** telefondan sağa kaydır sol sidebar, sola kaydır sağ sidebar; header butonları da açar; karartma overlay'i. Tablet/masaüstünde sabit.
- **Editor toolbar (klavye üstü):** varsayılan ekle (attachment: dosya/çizim/tarama/kamera/foto), Commands, Add link (uzun bas embed/external), Undo/Redo, Formatting keyboard, Block keyboard/Markdown Gamepad; bağlama duyarlı butonlar (list: indent/outdent/move/type; table: satır/kolon ekle/sil/taşı; code: dil; callout: tip); customize (sırala/kaldır/komut ekle/default restore); Commands listesi özelleştirme (önce seçilen komutlar).
- **Formatting keyboard:** seçimi biçimlendiren özel klavye: başlıklar, bold/italic/strike/code/highlight renkleri, listeler (bullet/ordered/task + indent), linkler, math/footnote; aynı tuşa basınca format kaldırma; seçim yoksa kelimeye/gelecek metne uygular.
- **Markdown Gamepad:** oyun kolu düzeninde özel blok klavyesi; sağ pad imleç, sol pad satırı taşı/girintile; orta tuşlar liste/quote/callout/code/math/embed/table; çöp kutusu paragraf sil; Select modunda pad'ler seçim başı/sonu, cut/copy/paste, select block/all; tablo içinde satır/kolon ekle/sil/hizala; kod bloğu dili/callout tipi seçici.
- **Pull-down command:** notun üstünden aşağı çekince tek komut çalışır (varsayılan Command palette); ayarlanabilir.
- **Quick capture / Share sheet / Widgets / Quick Settings tiles:** uygulamayı açmadan not yakalama (metin/ses, hedef kasa/klasör/günlük not/bookmark/not, template, otomatik başlık), paylaşım menüsünden yakalama, ana ekran widget'ları, Android Quick Settings tile'ları; mobilde "Full screen" okuma modu, floating navigation, native interface seçeneği, sistem geri jesti (edge swipe/Back), sistem yazı tipi ölçeği.

### 1.9 Uzantı modeli

- **View kaydı:** `ItemView` + `registerView(type, factory)`; leaf'e view yerleştirme `setViewState`, `getLeavesOfType`, `revealLeaf`.
- **Komut/kısayol, ribbon ikonu, durum çubuğu öğesi, ayar sekmesi, olay dinleme, dosya/bağlam menüsü öğeleri, URI/protocol handler, markdown post-processor, kod bloğu renderer, editor extension (CM6), graf filtre/grup/display kancaları.**
- **Tema/snippet:** CSS değişkenleri + `.css` dosyaları (Chromium gerektirir).
- Obsidian'ın JS/DOM eklentileri doğrudan Graphink'te çalışmaz (QuickJS sandbox + deklaratif UI + capability modeli farklı); bu nedenle "deneyim eşdeğerliği" Graphink API'siyle sağlanmalı.

### 1.10 Graphink mevcut durum vs Obsidian (gap tablosu)

| Alan | Graphink bugün | Obsidian hedefi | Gap / karar |
|---|---|---|---|
| Ana kabuk | Graf kanvası + yüzen hap butonlar; sol gezgin / sağ `NoteDrawer` | Ağaç workspace: ribbon + sol/sağ sidebar + sekmeli/bölmeli ana alan + durum çubuğu | **Kabuk baştan yazılacak** |
| Sekmeler/bölmeler | `workspace_layout.dart` modeli var (PaneLeaf/PaneSplit) ama UI sadece `WorkspaceTabsOverlay` listesi | Gerçek çoklu sekme, drag-drop split, pin, stacked, linked view, history | Model genişletilecek + gerçek layout renderer |
| Kenar çubukları | Sol dosya gezgini; paneller tek modal (`ContextPanelOverlay`) | Sol: explorer/search/bookmarks; sağ: backlinks/outgoing/outline/tags/properties/local graph; tab grupları, sabitlenebilir | View registry + sidebar tab sistemi |
| Ribbon / durum çubuğu | Yok | Özelleştirilebilir ribbon; sağ altta durum öğeleri | Yeni servisler + kayıt API'si |
| Editör | `NoteDrawer` içinde kaynak-vurgulu TextField; düzenle/oku geçişi; bul-değiştir, geçmiş, çakışma var | CM6 benzeri Live Preview + Source + Reading; auto-pair, smart list, tablo, katlama, `[[` completions, properties panel, slash, folding | **Yeni editör motoru + görünüm katmanı** |
| Okuma görünümü | `flutter_markdown_plus` ile temel Markdown + vikilink; embed/callout/tablo/görev/kod eksik/limitli | Zengin Obsidian markdown: callout tipleri, tablolar, task toggle, embeds, PDF/medya, footnotes, math, query blokları | Block renderer genişletilecek |
| Properties | `ContextPanel` içinde basit key-value dialog | Not üstünde tipli panel + global tip yönetimi + All properties + arama sözdizimi | Yeni properties editörü + görünümü |
| Dosya gezgini | Temel oluştur/yeniden adlandır/çöpten kurtar; popup menü; boş klasör | Sürükle-bırak, çoklu seçim, sıralama, auto-reveal, bağlam menüsü, duplicate, taşıma, kopyala/yol, dosya sistemi açma, aktif dosyayı takip | Faz U3 |
| Arama | Modal `GlobalSearchOverlay`; basit kelime araması/vurgu; backend FTS operatörleri kısmen var | Kalıcı kenar çubuğu görünümü, tam operatör grameri, sıralama, collapse/context, explain, bookmark, embed query, son aramalar | Rust parser genişletme + sidebar UI |
| Quick switcher / Command palette | Modal overlay'ler; temel fuzzy + son kullanılan yok/az | Kısayol/fuzzy/recent/pin/file menu, alias/başlık; komut pin/hotkey erişimi | Ortak "suggestion/quick-pick" altyapısıyla yenilenecek |
| Vault yönetimi | Örnek kasa + klasör seçici; yönetim ekranı yok | İlk açılış sihirbazı, vault switcher/manage vaults, create/open/rename/move/remove, bilgi | Yeni onboarding + vault manager |
| Ayarlar | Modal, sınırlı bölümler (dil/renk/font/dosya/modül/kısayol) | Tam kategorili ayarlar + arama + editor/files/appearance/interface/hotkeys/core/community/mobile | Ayarlar ekranı yeniden yazılacak |
| Tema/görsel dil | Yalnız koyu Monokrom+REC, sabit `AppTokens` | Obsidian nötr açık/koyu/system, accent, CSS-değişken benzeri tokenlar, fontlar, tema/snippet yönetimi | Token katmanı + bileşen kütüphanesi yeniden yazılacak |
| Kısayollar | Modül registry + ayarlardan tek kısayol düzenleme | Komut başına çoklu kısayol, çakışma/atama ekranı, Obsidian varsayılanları | Hotkey servisi + ayar UI |
| Bağlantılar/önizleme | Vikilink tıklama, backlink/outgoing/unlinked/outline panelleri var (modal sekme çipleri) | Sağ sidebar sekmeleri, sayfa hover önizleme, embed, alias, heading/block, link modifier'ları | View'lere taşıma + preview/embed motoru |
| Grafik/ilişki | `GraphCanvas`, Lens/Recall, yerel graf, `RelationQueryOverlay` | Graph view (global/local) bir görünüm; opsiyonel eklentiler | Korunacak; **Obsidian kabuğunda sekme/görünüm** olarak sunulacak; varsayılan açılış graf değil not olacak |
| Eklentiler | QuickJS sandbox, deklaratif view, komutlar, ayar formu, durum metni | Kapsamlı eklenti UI/komut/view/ribbon/status/menü/hook ekosistemi | API genişletme + manager/restricted mode/install UI |
| Mobil | Alt sheet drawer, tek `PopScope` geri, edge-to-edge, hareket azaltma | Header+nav bar+tab switcher+sidebar swipe+editor toolbar+formatting keyboard+gamepad+pull-down+quick capture | **Mobil kabuk baştan yazılacak** |

---

## 2. Hedef deneyim ve kapsam sınırı

### 2.1 "Obsidian seviyesinde" tanımı (kabul edilebilir eşdeğerlik)

- Kullanıcı Obsidian'ı açmadan günlük not alma, **yazma/okuma** (Live Preview/Source/Reading), **not yönetimi** (gezgin, taşıma, yeniden adlandırma, çöp, arama), **gezinme** (sekmeler, bölmeler, backlinks/outgoing/outline, quick switcher, page preview), **organizasyon** (properties, tags, bookmarks, workspaces), **kişiselleştirme** (ayarlar, hotkeys, core plugin'ler) ve **mobil kullanım** akışlarını aynı zihinsel modelle tamamlayabilmelidir.
- Etkileşimler (kısayollar, sağ tık bağlam menüleri, sürükle-bırak, hover önizleme, sekme davranışları, ayar kategorileri, mobil navigasyon) Obsidian kullanıcısına yabancı gelmemelidir.
- **Görsel dil:** Varsayılan görünüm Graphink/Neomodern tasarım dili — `knowledge/gorsel-dil-anayasasi.md` token'ları: `#09090B` grafit zemin, `#111114` yüzey, `#18181D` yükseltilmiş satır, `#FAFAFA` kemik beyazı metin/ana aksiyon, `#E5484D` REC sinyali, 4px ızgara, 1px çizgiler, 2–4px köşeler, Plus Jakarta Sans + JetBrains Mono, Lucide ikonlar, dekoratif gölge/gradyan yok. Obsidian'ın 4px ızgara, kompakt 13px UI yoğunluğu, sekmeli/sidebarlı iskeleti ve bileşen davranışları bu token'larla uygulanır. Açık tema, tema pazarı ve CSS snippet uyumu ileri sürüme bırakılır.

### 2.2 İlk sürüm (UX Parity v1) kapsamı

- **U1–U2:** Workspace kabuğu (gerçek sekmeler/bölmeler, sidebar'lar, ribbon, durum çubuğu) + editör (Live Preview/Source/Reading, Properties, temel Obsidian Markdown zenginliği, bul-değiştir, `[[` tamamlama, geçmiş).
- **U3:** İlk açılış/vault manager + tam dosya gezgini ve dosya işlemleri.
- **U4:** Arama (tam operatör seti), quick switcher, command palette, backlinks/outgoing/outline/tags/properties/bookmarks, page preview, daily notes, templates, file recovery UI, workspaces, mevcut Graph/Lens/Relation görünümlerinin entegrasyonu.
- **U5:** Ayarlar merkezi, hotkeys, core plugin yönetimi, Neomodern temel token/tipografi/erişilebilirlik düzenlemeleri, mevcut eklenti yöneticisinin yeni kabuğa taşınması.
- **U6:** Mobil çekirdek: header, alt navigasyon barı, tab switcher, sidebar swipe, editör toolbar'ı, temel biçimlendirme butonları.
- **U7:** Sertleştirme, performans, erişilebilirlik, test matrisi, doküman, migration ve release kapıları.

### 2.3 Sonraki sürümler (v1 sonrası)

- **Canvas ve Bases:** Obsidian'ın `.canvas` sonsuz tuval/not kartları ve `.base` özellik tabanlı tablo/kanban görünümleri. Graphink'te ilk sürümde yok; mevcut ilişki sorgu görünümü kendi "Bases-like" değerini korur, tam Canvas/Bases ayrı iş paketi.
- Genişletilmiş eklenti API'leri (harici eklentiler için yeni view/ribbon/status/menü/post-processor/editor hook'ları), eklenti mağazası/zip/uzak kurulum, Restricted mode geliştirmeleri.
- Gelişmiş mobil: Formatting Keyboard, Markdown Gamepad, pull-down Quick Action, Quick Capture + share sheet, Android widget/Quick Settings tile, floating navigation, gelişmiş native interface, tablet/foldable ince ayarları.
- Note composer, Footnotes view, Random/Unique note, Web viewer, Audio recorder, PDF/HTML export ve Markdown paketleme.
- Açık tema ve tema yönetimi/tema pazarı, sınırlı tema token dosyası içe aktarma; CSS snippet uyumu yok (gerekirse ayrı mimari araştırma).
- Pop-out pencereler, stacked tabs, Vim tuşları, çoklu imleç, gelişmiş graf animasyonları.
- Obsidian JS/DOM eklentileri ve Sync/Publish bulut servisleri hiç kapsamda değildir.

### 2.4 Graphink farklarının korunması

- Tipli/yönlü ilişkiler, `basis:`/`exception:` gibi ilişki türleri, Lens/Recall odak modları, yerel mini graf, ilişki sorgu görünümü ve Rust tabanlı hızlı indeks/arama Obsidian kabuğunun içinde **birinci sınıf görünüm/komut** olarak yaşar (Graph view, Relation query, Local graph görünümleri; ribbon komutları; komut paleti).
- Varsayılan açılış artık graf değil: son çalışma alanı (Obsidian gibi) açılır; graf görünümü bir sekme/kenar çubuğu görünümüdür.

---

## 3. Hedef mimari

### 3.1 Workspace motoru ve görünüm kayıt defteri

**Veri modeli (`lib/core/workspace_layout.dart` genişletilir / yeni `workspace_engine/`):**

- `WorkspaceNode`: `WorkspaceSplit` (axis: horizontal/vertical, ratio, children) ve `WorkspaceTabs` (tabs: `WorkspaceLeaf[]`, activeId) olarak ikiye ayrılır.
- `WorkspaceLeaf`: `id`, `viewType` (`note`, `graph`, `localGraph`, `search`, `fileExplorer`, `backlinks`, `outgoing`, `outline`, `tags`, `properties`, `allProperties`, `bookmarks`, `relationQuery`, `plugin:<id>.<view>`), `state` (path, query, pinned view target vb.), `history` (geri/ileri için path/view stack), `pinned` (sabitlenmiş sekme).
- `Workspace` kökü: `leftSidebar` (WorkspaceSplit/WorkspaceTabs), `rightSidebar`, `main` (root split), her sidebar için `collapsed`, `width`, ribbon item listesi.
- Sürüm alanı ve migration: `workspace.json` v2 şeması; eski `.graphink/workspace.json` v1 `PaneLeaf/PaneSplit` düğümlerini otomatik dönüştür; bozuk JSON'da varsayılan çalışma alanı.

**Görünüm kayıt defteri (`ViewRegistry`):**

- `ViewDescriptor`: `type`, `displayName` (l10n), `icon`, `create(context, leaf)`, `canClose`, `isSingleton`, `sidebarOnly`, `onActiveFileChanged` (bağlı görünümler için), `serialize(leafState)`, `deserialize`.
- Modüller (`ModuleRegistry`) ve eklentiler aynı `ViewRegistry`'ye yazar; eklenti görünümleri `plugin:<id>:<viewId>` tipiyle burada görünür.
- Her `ViewContext` erişir: `WorkspaceController`/core, `ViewRegistry`, `CommandRegistry`, `HotkeyService`, `LayoutService` (aç/odakla/split et/kapat), `UiService` (modal, menü, toast/prompt), `l10n`.

**Flutter layout bileşenleri (`lib/ui/workspace/`):**

- `WorkspaceShellV2`: `Row(ribbon?, leftSidebar(collapsible+resizable), Expanded(main), rightSidebar(collapsible+resizable), statusBar)`; tablet/telefon için ayrı responsive adaptasyon.
- `PaneSplitView`: recursive split renderer, sürüklenebilir ayırıcılar (double-click sıfırlama), minimum boyutlar, orana göre `Expanded`/`FractionallySizedBox`.
- `TabStrip`: scrollable sekmeler, aktif/pinli/görünüm ikonu, kapatma düğmesi, yeni sekme `+`, çoklu satır/taşma, sürükle-bırak başlangıcı (`Draggable` + overlay hayalet), sağ tık menüsü, orta tık kapatma, tekerlek ile yatay kaydırma.
- `DropZoneOverlay`: sekme sürüklerken hedef bölgeleri (sol/sağ/üst/alt/orta/kenar çubuğu) vurgulama; bırakınca taşı/split/kenar çubuğuna sabitle.
- `ViewHost` + `KeepAlive`/`IndexedStack`: her leaf'in durumu (scroll, editör controller, arama sorgusu) sekmeler arası korunur; arka planda kalan editörler dispose edilmez (RAM limiti için maksimum sekme/leaf politikası).
- `SidebarTabs`: ikon şeritli dikey sekme grubu, sürükle-bırak yeniden sıralama, sabitlenmiş pane hedefi.
- `Ribbon`: dikey ikon listesi, sürükle-bırak sıralama, sağ tık gizle/göster, komut çalıştırma, tooltip.
- `StatusBar`: kayıtlı durum öğeleri (backlink sayısı, editör modu, kelime/karakter, eklenti durumları, güncelleme), mobilde ayrı düzen.
- `WorkspaceHistoryService`: leaf bazlı geri/ileri yığını, sekme kapatma/geri açma yığını, son notlar.

**Servisler:**

- `CommandRegistry` (mevcut `CommandRegistry` genişletilir): komut id, başlık (l10n + İngilizce arama alias'ları), grup, ikon, varsayılan kısayol(lar), `check`/`run`, bağlam duyarlılığı; `addCommand` modül/eklenti API'si.
- `HotkeyService`: platforma göre `Ctrl/Cmd`, çoklu binding, persisted `hotkeys.json`, çakışma tespiti, kısayol kaydetme modu (tuş yakalama dialog'u), varsayılana sıfırlama.
- `QuickPickService`: tek modal altyapısı: command palette, quick switcher, dosya taşıma, template seçimi, tema seçimi, hotkey atama; fuzzy skorlama, recent/pinned, klavye navigasyonu (oklar/Enter/Shift+Enter/Ctrl+Enter/Esc/Right), alt eylem menüsü.
- `ContextMenuService`: sağ tık/uzun bas menüleri; masaüstünde `showMenu` benzeri popup, mobilde bottom sheet; öğeler modül/eklenti tarafından genişletilebilir; klavye ile gezilebilir, tooltip ve kısayol gösterir.
- `UiService`: notice/toast (sağ üst/sağ alt), onay dialog'ları, rename/move/düzenle prompt'ları, ilerleme/snackbar; `FileMenuService` dosya bağlam menüsü öğeleri; `StatusBarService`; `RibbonService`.

### 3.2 Editör motoru — araştırma sonucu ve karar yolu

> Melih (2026-12-26): editör motorundan emin değil. Bu yüzden motor önceden seçilmiyor; **U0 spike'ı** iki saf Flutter adayını aynı kabul setiyle ölçer, sonucu Melih'e sunar ve U2'ye ancak onaydan sonra geçilir. Varsayılan tercih saf Flutter/bağımlılık-hafif paket (fork gerekebilir); WebView+CM6 yalnız kabul gate'leri düşerse ve Melih onaylarsa devreye girer.

**Gereksinimler (Obsidian Live Preview eşdeğeri):**

1. Tek kaynak Markdown; caret/seçim aralığa girince sözdizimi görünür, çıkınca biçimli gizlenir.
2. UTF-16 doğru imleç/seçim, IME/composition (Türkçe dead key `^` vb.), geri al/yinele birleştirme, panoya kes/kopyala/yapıştır, çoklu satır seçim.
3. Blok düzenleme: başlık, paragraf, liste/task/ordered, alıntı, kod bloğu, tablo, callout, yatay çizgi; task checkbox tıklama; tablo hücre/satır/kolon; kod dil seçimi.
4. Inline: bold/italic/strike/highlight/code/links/wikilinks/embed/`==`/math/footnote.
5. `[[` otomatik tamamlama (not/alias/heading/block), `#tag`, `/` slash komutları, auto-pair, smart list, Tab girinti, başlık/liste katlama, satır numaraları, bul/değiştir.
6. 2000 satırlık belgede 60 fps ve <16 ms girdi gecikmesi; 5 MB dosyada çökme olmaması; düşük RAM.
7. Lisans uyumlu (MIT/Apache/BSD), bakımı süren veya fork edilebilir kod; test edilebilir API.

**Adaylar (2026-12-26 araştırması):**

| Aday | Artılar | Eksiler / riskler | Karar |
|---|---|---|---|
| `livemd_flutter` 0.6.1 (MIT, Aralık 2026) | Saf Dart/Flutter, bağımlılık az; Obsidian modelini hedefliyor: tek global `TextEditingValue`, caret/seçimde kaynak açma, IME/composition, geri al/yinele, başlık/inline/list/code/tablo/callout, medya, task, `[[wikilink]]` linkleri; `onWikiLinkTap`, tema, line numbers 0.6.1; test fixture `obsidian_live_preview_matrix.md` | Yeni/düşük kullanım (330 indirme, 1 like); unverified publisher; wikilink embed/transclusion, math, footnote, reference link ve tam CommonMark delimiter kapsamı yok; `![[...]]` yok; masaüstü Linux Wayland clipboard test edilmemiş; fork/katkı gerekebilir | **Birincil spike adayı**; MIT lisans; `GraphinkEditor` arkasında sarmalanır; gerekirse fork edilip `![[embed]]`/callout/properties/autocomplete eklenir |
| `live_markdown_editor` 0.11.0 (MIT, Eylül 2026) | Saf Dart/Flutter; Raw/Live/Read üç mod; CommonMark 0.31.2 + GFM tablo/task/strike/highlight; folding + satır numaraları; genişletilebilir sözdizimi (custom syntax/extension API, widget part/semantics); native selection menüleri (Linux GTK, Android ActionMode); auto-pair/wrap/smart lists/autoCloseFences; programatik komutlar; goldens/örnek uygulama | Wikilink/embed/callout yerleşik değil (extension yazılmalı); folding/table/callout kapsamı Obsidian'a göre sınırlı; unverified publisher (GitLab) | **İkincil aday / fallback**; extension API'siyle wikilink/callout/embed eklemek mümkün |
| Mevcut `TextField` + highlight (ilerletme) | Zaten entegre, bağımlılık yok | Live Preview için gereken gerçek inline gizleme/widget/tablo/IME/geri al davranışını baştan yazmak çok yüksek maliyet | Yalnız kısa vadeli geçiş; hedef değil |
| `flutter_code_editor` 0.3.5 | Olgun, 233 like, syntax/folding | Kod editörü; Markdown Live Preview/Blok düzenleme yok; TextField tabanlı (gizli satırlarda fullText yönetimi) | Uygun değil |
| `super_editor` 0.2.7 | Zengin belge editörü | Rich document modeli Markdown kaynağına birebir değil; 2024'ten beri stabil sürüm yok; Linux/Windows doğrulanmamış; WYSIWYG Markdown söz dizimi gizleme değil | Uygun değil |
| WebView + CodeMirror 6 (Electron'a dönmeden yalnız editör) | Obsidian'ın gerçek motoru; decorations/Lezer/extension ekosistemi; davranış birebir | Linux/Windows/Android WebView eklentileri + JS varlık paketleme + Flutter↔JS köprüsü + IME/odak/klavye/pano sorunları; RAM artışı; lisans (CM6 MIT) uygun ama bakım riski yüksek | **Fallback**; yalnız yukarıdaki iki paket kabul ölçütlerini geçemezse ve performans/IME gate'i geçilirse |

**Karar yolu (U0 spike'ı):**

1. `livemd_flutter` ve `live_markdown_editor` ile iki haftalık (veya 2-3 günlük yoğun) spike: aynı `editor_acceptance` senaryo seti (Türkçe IME, 2000 satır performans, tablo/task/callout/link/wikilink, geri al/yinele, bul/değiştir, tema, Linux Wayland/X11, Android emülatör) çalıştır.
2. Puanlama: davranış doğruluğu (%40), IME/performans (%25), genişletilebilirlik (%20), bakım/lisans/bağımlılık (%15).
3. Karar: kazanan paket **vendor/pin** edilir (`third_party/` veya git tag), gereken eksikler (wikilink embed, properties entegrasyonu, `[[` completion callback, callout, math/footnote, Türkçe dead-key düzeltmeleri, bul-değiştir API'si) Graphink tarafında yamalanır veya paketin extension API'siyle eklenir. Lisans dosyası `LICENSES.txt` ile kaydedilir.
4. Fallback tetikleyicileri: 2000 satırda >16 ms girdi veya <50 fps; IME/dead-key kırılması; task/tablo/caret davranışının düzeltilememesi; paketin bakımsız kalması. Bu durumda yalnız editör yüzeyi için WebView+CM6 araştırma kararı ayrıca Melih'e sunulur.

**Editör soyutlaması:**

- `MarkdownDocument` (path, content, revision, dirty), `MarkdownEditorController` adaptörü (text/selection/composing, undo/redo, command'lar, decoration/settings, scroll, focus).
- `EditorViewMode { livePreview, source, reading }`; aynı belge için sekme başına mod; `Ctrl+E` toggle; `Ctrl`+view switcher ile yan yana edit+read (yeni pane klonu).
- `EditorCommands`: bold/italic/code/link/wikilink/task/list/quote/callout/table/code block, indent/outdent, fold/unfold, insert template/date/time, find/replace, rename link, format on selection; kısayol ve mobil toolbar/formatting keyboard bu servisi çağırır.
- `EditorAutocomplete`: `[[` (not/alias/heading/block; dosya yoksa oluştur), `#etiket`, `/` slash komutları, Markdown link önerileri; mevcut Rust `quick_switch`/headings/blocks indeksini kullanır.
- **Properties panel:** not gövdesinin üstünde ayrı Flutter bileşeni (satırlar, tip ikonları, autocomplete/tarih seçici/tag/link/list editörü, klavye navigasyonu, undo entegrasyonu). Kaynak modunda ham YAML. Property tip kayıtları vault `.graphink/property-types.json`.
- **Reading view:** `flutter_markdown_plus` üzerine özel block renderer ya da kendi AST renderer'ı: Obsidian Flavored Markdown (frontmatter hariç), wikilink/mdlink tıklama, embed çözümü (not başlığı/blok, görsel/PDF/ses/video), callout tipleri/katlanabilir/iç içe/renk, tablo hizalama, task toggle, kod vurgulama + kopyala, footnotes, math, query blokları, `==highlight==`. Seçim/kopyalama/context menu.
- **Bul/değiştir:** not içi arama (aksan duyarsız, regex/match case opsiyonel), önceki/sonraki, replace/replace all, tüm eşleşmeleri seç; bul çubuğu editör üstünde/altında Obsidian gibi.
- **Dosya geçmişi/kurtarma:** mevcut snapshot altyapısı; History modal: liste, tarih, önizleme, diff görünümü, Restore/Copy, ayarlanabilir aralık/saklama.

### 3.3 Görsel tasarım sistemi (Neomodern / Keskin Kontrastlı Araç)

- **Temel:** Mevcut `AppTokens` ve `knowledge/gorsel-dil-anayasasi.md` korunur ve genişletilir (`lib/theme/tokens/`): `canvas #09090B`, `surface #111114`, `elevated #18181D`, `overlay #141418`, `border #27272C`, `borderStrong #3A3A42`, `inkPrimary #FAFAFA`, `inkSecondary #9A9AA3`, `inkMuted #63636B`, `signalRec #E5484D`, `statusOk`, `statusWarn`. Yeni bileşenler için semantik roller: `surfaceSidebar`, `surfaceTabActive`, `surfaceHover`, `inputBackground`, `focusRing`, `selection`, `editorBackground`, `editorText`, `link`, `callout*`, `highlight`, `scrollbar`.
- **Geometri/tipografi:** 4px ızgara; UI ölçeği 11/12/13/15/20px (Obsidian yoğunluğuna uygun kompakt satır yükseklikleri: sekme 32px, ağaç satırı 26–28px, kenar çubuğu 13px UI); editör metni 16px/1.5 (tercih edilen serif/sans; JetBrains Mono kod için); radius 2–4px; 1px çizgiler; dekoratif gölge/gradyan yok; Lucide ikonları 14–16px.
- **Bileşen kütüphanesi (`lib/ui/kit/`):** `GButton`, `GIconButton`, `GInput`, `GDropdown`, `GToggle`, `GModal`, `GMenu`, `GTooltip`, `GTab`, `GSidebarItem`, `GTreeItem`, `GScrollbar`, `GNotice`, `GStatusItem`, `GPrompt`, `GEmptyState`, `GDivider`, `GSplitHandle`. Material varsayılan görünümü kullanılmaz; tümü token'lardan beslenir, klavye odağı, hover/active/disabled durumları, TR taşma (`maxLines`+`ellipsis`), erişilebilirlik semantics içerir.
- **Tema modu:** İlk sürümde varsayılan **Neomodern dark**; kullanıcı arayüzden yalnız vurgu/sinyal tonu, font boyutu/ölçek ve reduced-motion değiştirebilir (ileri sürümde açık tema + tema token dosyaları). Mevcut `AppTheme`/`AppTokens` geçişi kademeli yapılır; eski ekranlar yeni token'larla uyumlu hale gelene kadar bozulmaz.
- **Erişilebilirlik:** kontrast AA (Neomodern koyu yüzeylerde min 4.5:1 metin), klavye odak halkası (`borderStrong`/`signalRec` ince çerçeve), tooltip/semantics, `MediaQuery` text scale, reduced motion, RTL altyapısı.
- **Görsel regresyon:** desktop 1440x900, tablet 768x1024, phone 390x844; TR/EN; boş/uzun/çok sekmeli durumlar için golden testleri; Obsidian'ın nötr mor teması kopyalanmaz.

### 3.4 Arama ve sorgu altyapısı

- Rust `search.rs` mevcut AND/OR/NOT, tırnak, regex, `path:`, `file:`, `tag:`, `line:`, `section:` vb. altyapısını **Obsidian tablosundaki tüm operatörler** için tamamla/doğrula: `content:`, `match-case:`, `ignore-case:`, `block:`, `task:`, `task-todo:`, `task-done:`, property sorguları (`[prop]`, `[prop:value]`, `[prop:null]`, karşılaştırma `> < <= >=`, nested `OR`/parantez), regex bayrakları; hata mesajları (geçersiz regex/sözdizimi).
- İndekse ek alanlar: task satırları/durum, başlık yolu/section aralıkları, property değerleri/tipleri, blok kimlikleri; FTS5 + filtre indeksleri. Arama sonuçları: dosya bazlı gruplar, eşleşme aralıkları/bağlam satırları, sıralama alanları (relevance/filename/modified/created), toplam sayı, took ms.
- `explain(query)` üretimi: ayrıştırılmış ifadeyi insan diline çeviren açıklama; "Copy search results"; `query` kod bloğu embed'i (Reading/Live Preview'da canlı sonuç listesi).
- Arama geçmişi (son sorgular), bookmark, seçili metinle açma, dışlanan dosya filtreleri (`.obsidian/app.json` `userIgnoreFilters` + Graphink ayarları), büyük kasada streaming/pagination.
- Quick switcher skorlama: başlık/alias/yol + recency + boşluk/noktalama ayrımı; excluded dosyaları düşük öncelik; "tam adla yeni not" davranışı.
- Command palette: komut başlığı + İngilizce alias + grup + kısayol; fuzzy; son kullanılan; pin; komut bağlamı (editörde misin, aktif not var mı) check.

### 3.5 Kalıcılık ve veri düzeni

`.graphink/` altında (`.obsidian/` salt okunur uyumluluk korunur):

- `workspace.json` v2: workspace ağacı, sidebar/ribbon, açık sekmeler, oranlar, odak.
- `app.json`: dosya/bağlantı ayarları (varsayılan not konumu, şablon, ek konumu, link biçimi, silme davranışı, excluded, otomatik link güncelleme, config folder override, URI callback).
- `appearance.json`: scheme, accent, fontlar, font boyutu, tema seçimi, snippet listesi/aktiflik.
- `hotkeys.json`: komut→çoklu kısayol.
- `core-plugins.json`: çekirdek modül aç/kapa durumu (mevcut `modules.json` migration).
- `community-plugins.json`: eklenti etkinleştirme/güven durumu (`plugins.json` migration), `plugins/<id>/data.json`.
- `bookmarks.json` (mevcut), `workspaces.json` (adlandırılmış düzenler), `property-types.json`, `search-history.json` (veya app settings), `recovery/` (mevcut snapshot'lar), `themes/`, `snippets/`.
- Device-local global prefs (path_provider): son açılan kasalar listesi, pencere boyutu, mobil cihaz ayarları; kasa içi ayarlar sync edilebilir kalır.
- Eski `workspace.json`, `modules.json`, `settings.json` migration + bozulma kurtarma (mevcut `VaultStateStore` ile atomik yazma).

### 3.6 Mobil mimari

- Responsive breakpoint'ler: phone (`<600`), tablet (`600–1024`, katlanabilir), desktop.
- `MobileShell`: header (sol sidebar / more options / sağ sidebar), içerik (aktif leaf view; tablette üstte tab strip), alt navigation bar (düzenlenince gizlenir, editör toolbar gelir), tab switcher sheet, sidebar drawer'lar (kenardan swipe + örtü), pull-to-run Quick Action, geri jesti sırası (önce modal/menü → sidebar → overlay → önceki sekme? Obsidian history) .
- `MobileEditorToolbar`: yatay kaydırmalı ikonlar, klavye üstünde; bağlamsal butonlar; configure sheet (sıralama/kaldırma/komut ekleme/default restore); `FormattingKeyboard` ve `MarkdownGamepad` (tablo modu, seçim modu) ayrı bileşenler; sistem klavyesi ↔ özel klavye geçişi.
- `TabSwitcher`: grid/list sekmeler, swipe kapatma, uzun bas menü, tümünü kapat, pin; navigation bar swipe ile sekme değiştirme.
- Quick capture: uygulama içi hızlı yakalama sayfası + Android share intent (metin/dosya paylaşımı → yeni not/ekleme hedefi); widget/Quick Settings tile (Android native, Glance/RemoteViews) ayrı iş paketi (U6 sonu).
- Native interface: Android'de sistem diyalogları/date picker/share sheet; edge-to-edge; sistem yazı ölçeği; pil/hareket azaltma (mevcut `reducedMotion`, animasyon süreleri).
- Tablet: masaüstü düzenine yakın; ribbon sol, tab strip üstte, split panes; phone'da ribbon nav bar More menüsünde.

### 3.7 Uzantı modeli ve Graphink farkları

- **Genişletilmiş `ModuleContext`:** `registerView`, `addRibbonIcon`, `addStatusBarItem`, `addCommand`, `addSettingTab`/declarative settings, `addFileMenuItems`, `addEditorMenuItems`, `registerMarkdownPostProcessor`, `registerCodeBlockRenderer`, `registerGraphFilter/Layout`, `registerProtocolHandler`, `onLayoutReady`, `onActiveFileChanged`, `onFileOpen`, `onVaultChange`, `registerEditorExtension` (sınırlı deklaratif Live Preview decoration API'si).
- **Eklenti yöneticisi:** Restricted mode; kurulu eklentiler listesi (ayar/kısayol/izin/etkinleştirme/kaldırma), yerel klasör/zip kurulum + hash/izin onayı, güncelleme kontrolü (yerel/URL opsiyonu), hata/çökme izolasyonu, eklenti başına data/settings, komutlar/ribbon/view'ler host kayıtlarına bağlanır, güvenlik capability modeli korunur.
- **Değişkenler:** Obsidian `.obsidian/plugins` ve `styles.css`/CSS snippet'ları çalıştırılmaz; Graphink eklenti API'si eşdeğer yetenek sunar. Bu sınır dokümantasyonda ve UI'da açıkça belirtilir.
- **Graphink özel görünümler:** Global graph, local graph, relation query ("Bases-like" typed relations), Recall/Lens modları, plugin views — hepsi `ViewRegistry` üzerinden sekme/kenar çubuğu görünümü; komut paletinde karşılıklı komutlar; ribbon ikonları.

---

## 4. Uygulama fazları

Her faz sonunda: `dart format`, `flutter analyze --no-fatal-infos` (0 hata/uyarı), `dart run tool/check_l10n.dart`, etkilenen widget/golden testleri, `cargo fmt/clippy/test` (Rust değiştiyse) ve Linux `--release` build; fazlar mantıklı commit'lere bölünür, CI yeşil olmadan sonraki faza geçilmez.

**İlk sürüm yolu: U0 → U1 → U2 → U3 → U4 → U5 → U6 → U7 (sertleştirme).**

### U0 — Keşif kilidi, Neomodern bileşen taslağı ve editör spike'ı (S–M)

- Obsidian Help'ten çıkarılan davranış listesini `docs/ux-parity-checklist.md` olarak yaz; her madde için test edilebilir kabul ölçütü.
- `AppTokens` genişletme taslağı (semantik roller, yoğunluk, tipografi) ve temel `G*` bileşen mock'ları (buton, input, tab, tree item, menü, modal, durum çubuğu) Neomodern diliyle Flutter'da prototip; golden örnekleri.
- **Editör spike'ı (Melih kararı beklenir):** `livemd_flutter` ve `live_markdown_editor` örnek uygulamada aynı belge setiyle karşılaştırılır; IME (Türkçe dead-key), 2000 satır performans, Linux Wayland/X11, Android emülatör, tablo/task/callout/wikilink, tema, erişilebilirlik; puanlama raporu + lisans notu Melih'e sunulur.
- Mevcut `workspace.json`/`modules.json`/`settings.json` şemalarının v2 taslağı ve migration testleri.
- **Çıkış kriteri:** Bileşen görselleri onaylı; editör motoru seçimi/planı Melih onaylı; parity checklist onaylı.

### U1 — Yeni workspace kabuğu: layout, sekmeler, sidebar, ribbon, durum çubuğu (XL)

- `WorkspaceNode`/`WorkspaceLeaf` v2 modeli + JSON serialize/deserialize + v1 migration; birim testleri.
- `ViewRegistry`, `ViewContext`, `UiService`, `ContextMenuService`, `QuickPickService` iskeleti; mevcut `NoteDrawer` içeriğini `NoteView` leaf'ine taşı (ilk görünüm), grafik/ilişki/panel overlay'lerini view'lere taşıma planı.
- `WorkspaceShellV2` + recursive split + resizable dividers + TabStrip (yeni/kapat/seç/sağ tık/split/pin/drag-drop/drop-zone) + `SidebarTabs` + `Ribbon` + `StatusBar` + tab history/geri-ileri.
- Sol sidebar: file explorer + search + bookmarks sekmeleri; sağ sidebar: backlinks/outgoing/outline/tags/properties/local graph sekmeleri; aktif notu izleme/pinleme.
- Varsayılan açılış: son çalışma alanı/not; boş kasa için Obsidian benzeri boş durum ve hızlı eylemler; graf artık sekme/görünüm.
- Klavye: `Ctrl+T/W/Tab/Shift+Tab/1..9/Shift+T`, `Ctrl+P/O/Shift+F/E`, `Ctrl+F/H`, `F2`, `Ctrl+,`; odak halkaları.
- **Kabul:** 3 sekme + yatay/dikey split + sidebar drag-drop yeniden düzenleme; yeniden başlatınca layout aynen açılır; bozuk workspace JSON'da güvenli varsayılan; TR/EN; desktop/tablet/phone taşma yok; widget + golden testleri.

### U2 — Not görünümü, editör, okuma ve properties (XL)

- `GraphinkEditor` adaptörü + U0'da onaylanan motor entegrasyonu; Live Preview/Source/Reading geçişi (`Ctrl+E`, durum çubuğu, more options, yan yana `Ctrl`+view switcher); sekme başına mod/scroll/selection korunumu.
- Obsidian Markdown zenginliği: `[[wikilink]]`/alias/heading/block + completion; `![[embed]]` (not/başlık/blok/görsel/PDF/ses/video), calloutlar, tablolar, task toggle, kod vurgulama/kopyalama, yatay çizgi, dipnot (motor destekliyorsa), `==highlight==`, source mode'da ham YAML.
- Properties editörü (not üstü, tipler, tarih/checkbox/list/tags/link, add/remove, `properties.json` tipleri) + Source/Visible/Hidden + klavye kısayolları.
- Editör davranışları: auto-pair, smart list, Tab/Shift+Tab, devam/çıkış, `[[`/`#`/`/` tamamlama, yapıştırma HTML→Markdown, dosya sürükle-bırak ekleme/embed, bul/değiştir (`Ctrl+F/H`), katlama, satır numaraları, girinti kılavuzları, kelime sayacı, otomatik kayıt + çakışma UI'ı, geçmiş modalı (diff/restore/copy).
- Reading view renderer (yukarıdaki zenginlikler), link tıklama/modifier'lar, task tıklama, seçim/kopyalama/context menü.
- Editör performans/IME testleri; 2000 satır/5 MB senaryoları; erişilebilirlik testleri.
- **Kabul:** Obsidian Live Preview davranış matrisinin ≥%90'ı; Türkçe IME/dead-key; 2000 satırda ≥55–60 fps ve <16 ms girdi; `[[` tamamlama; properties round-trip; bul/değiştir; tüm mevcut parser/widget testleri yeşil.

### U3 — Kasa yönetimi, dosya gezgini ve dosya işlemleri (L)

- Vault manager / ilk açılış: açılış ekranı (Create new vault, Open folder as vault, sandbox/help), vault switcher (profil menüsü), kasa listesi (yol, not sayısı, son açılış, bozuk/eklenti uyarısı), create/open/rename/move/remove/copy vault ID; son açılan kasalar; kasa değişince workspace/settings yeniden yükleme; açık kenar çubuğu altında Vault profile.
- File explorer tamamlanması: yeni not/klasör (kök/bağlam), inline rename, duplicate, move file to (klasör seçici), drag-drop taşıma (çoklu seçim Alt/Shift), silme onayı + trash davranışı (sistem/`.trash`/kalıcı), sıralama (isim/modified/created asc-desc), auto-reveal aktif dosya, expand/collapse all, search in folder, context menu (Obsidian dosya/klasör menüsü), copy path (vault/system/Graphink URL), reveal in system explorer/open default app, bookmark, dışlanan dosyalar.
- Dosya işlemleri backend sertleştirme: rename'de link güncelleme ayarı (auto/prompt/off), çakışma/izin hataları için anlaşılır mesajlar, çöp kutusu/undo, çoklu dosya işlemleri.
- **Kabul:** Obsidian dosya gezgini davranış listesi; drag-drop taşıma ve çoklu seçim widget testleri; kasa oluştur/aç/taşı/remove entegrasyon testleri; bozuk kasa/ayar kurtarma.

### U4 — Keşif ve gezinme görünümleri (XL)

- Search sidebar görünümü: tam operatör parser'ı (Rust), sonuç grupları/bağlam/vurgu, match case, regex, collapse, context, explain, sort, copy, bookmark, arama geçmişi, seçili metinle açma, excluded filtreleri, `query` embed; FTS indeks genişletmeleri + testler.
- Quick switcher ve command palette yeniden yazımı (`QuickPickService`): fuzzy, recent, pinned, file menu (Right arrow), Shift+Enter create, Ctrl+Enter new tab, alias/heading; komutlar için hotkey görüntüleme/pin/Go to hotkeys; komutların tamamı (core + Graphink + mevcut plugin komutları) kayıtlı.
- Backlinks/outgoing/unlinked/outline/tags/properties/bookmarks görünümlerinin sidebar'a taşınması: collapse/context/sort/filter, unlinked mention'dan link oluşturma, outline tıkla/sırala, tag ağacı + rename/nest, bookmark grupları + drag, All properties + rename, file properties.
- Page preview hover popover (okuma/gezgin/arama/backlink; editörde Ctrl+hover), link modifier davranışları, alias/heading/block/embed çözümü, unresolved link oluşturma.
- Daily notes, Templates (dialog + variables + default template), File recovery UI, Word count, Slash commands, Workspaces (save/load/delete), Graph view (global/local mevcut özellikler + filtre/grup/ayarlar) ve mevcut Lens/Recall/Relation query görünümlerinin sidebar/sekme entegrasyonu.
- **Kabul:** Obsidian arama operatörlerinin tamamı testli; 10k notta (onayla) hedefler; tüm keşif görünümleri sidebar/sekme olarak çalışır; page preview; quick switcher/command palette davranış testleri; bookmarks/tags/properties işlemleri.

### U5 — Ayarlar, kısayollar, çekirdek eklenti merkezi ve Neomodern ayarları (L)

- Ayarlar penceresi (masaüstü modal, mobil sheet): sol kategori listesi + arama; General/Editor/Files and links/Appearance/Interface/Hotkeys/Core plugins/Plugins/About (Graphink uyarlaması; hesap/lisans yerine güncelleme/changelog/yardım).
- Tüm ayarların gerçek davranışa bağlanması: Editor ayarları editör motoruna; Files ayarları controller/backends; Interface tab title bar/ribbon/window frame/zoom; Hotkeys servisi; Core plugins toggle + ayar/hotkey erişimi; mevcut eklenti yöneticisinin (Restricted mode, kurulu eklentiler, yerel kurulum/kaldırma, izin/ayar) yeni kabuğa taşınması.
- Appearance (ilk sürüm): Neomodern dark varsayılan; sinyal/vurgu tonu, font boyutu + hızlı zoom (`Ctrl+scroll`, komutlar), reduced-motion, arayüz metin ölçeği; ileri sürüm açık tema/tema dosyaları için yer hazırla (CSS snippet yok).
- Varsayılan kısayol seti Obsidian ile eşleşir; kısayol düzenleme/çoklu atama/çakışma/`Restore defaults`; komut paletinde görünür.
- Ayarlar arama altyapısı; ayarların kasa bazlı/cihaz bazlı kalıcılığı; bozulma kurtarma.
- **Kabul:** Obsidian Settings ilk-sürüm kategorilerindeki her kontrolün işlevsel karşılığı; ayar değişince anında etki + yeniden başlatma kalıcılığı; golden testler desktop/mobile.

### U6 — Mobil çekirdek deneyim (L)

- `MobileShell`: header (sol/sağ sidebar + more options), alt navigation bar (tabs/quick switcher/back-forward/new+more) temel hali, tab switcher sheet + swipe kapatma/pin, navigation bar swipe ile sekme geçişi, sidebar swipe açma/kapama + overlay, geri jesti/PopScope öncelik sırası, tablet düzeni.
- Editör toolbar'ı (klavye üstü, temel): ekle/bağlantı/komutlar/geri al-yinele/biçimlendirme kısayolları; klavye açılınca nav bar gizleme, sistem klavyesine dönüş, bağlamsal list/tablo/kod/callout butonları (temel).
- Full-screen reading, sistem text scale, edge-to-edge, güvenli alan yönetimi, dokunma hedefleri ≥44px, hareket azaltma, pil hijyeni, keyboard açıkken scroll/IME, Android back/predictive back testleri.
- **Kabul:** Obsidian Mobile Navigation dokümanındaki temel akışlar; Android emülatör/cihaz ve Linux masaüstünde widget/integration testleri; TR IME; düşük RAM; dikey/yatay.

### U7 — Sertleştirme, performans, erişilebilirlik, dokümantasyon ve ilk sürüm kapısı (M–L)

- Kapsamlı test matrisi: her parity checklist maddesi için widget/integration testi; golden ekran görüntüleri; Android/Linux gerçek cihaz/oturum duman testi; bozulma/kurtarma/çökme; büyük kasa (10k/50k yalnız Melih onayıyla), 5 MB not, 2000 satır editör.
- Performans bütçeleri: ilk kare <1.5 s, not açma/geçiş p95, arama/quick switch hedefleri, editör <16 ms girdi, idle RSS, bellek sızıntısı; `docs/benchmarks.md` güncelle; regresyon >%10 bloklayıcı.
- Erişilebilirlik denetimi: klavye ile tüm akışlar, odak tuzağı yok, ekran okuyucu etiketleri, kontrast, text scaling, reduced motion, RTL; i18n EN/TR eksiksiz + `tool/check_l10n.dart` CI.
- Doküman: `docs/ARCHITECTURE.md`, `docs/UX-PARITY.md`, `docs/PLUGIN_API.md`, README; eski UI'dan veri migration rehberi; eski overlay/ölü kod temizliği; `LICENSES.txt` (editör paketi).
- Release disiplini: her fazda Linux `--release` + CI; platform release CI (Linux/Windows/Android) yeşil; 1.0 tag yalnız Melih onayıyla; kısa release notu + SHA-256; güncelleyici uyumu.
- **Çıkış kriteri:** Parity checklist yeşil; tüm CI matrisi yeşil; bilinen sınırlar dokümanlı; Melih görsel/deneyim onayı.

### v1 sonrası fazlar (özet)

- **U8 — İleri özellikler:** Canvas/Bases, Note composer/Footnotes/Random/Unique note/Web viewer/Audio recorder, PDF/HTML export.
- **U9 — Mobil ileri:** Formatting Keyboard, Markdown Gamepad, pull-down Quick Action, Quick Capture + share sheet, Android widget/Quick Settings tile, floating nav, native interface.
- **U10 — Eklenti/tema ekosistemi:** Genişletilmiş plugin API'leri (view/ribbon/status/menü/post-processor/editor hook), plugin manager mağaza/zip/update, tema token dosyaları/açık tema/tema yönetimi, opsiyonel pop-out/stacked tabs/Vim.

---

## 5. Test, kabul ve kalite kapıları

### 5.1 Test piramidi

- **Birim:** workspace layout serialize/migrate, hotkey binding/çakışma, query parser (Rust), property tipleri, autocomplete skorlama, link/embed çözümü, theme token çözümü, path/filename izinleri.
- **Widget:** her görünüm (note, explorer, search, backlinks, outline, tags, properties, bookmarks, settings, plugin manager, mobile toolbar/gamepad), tab/split drag-drop, context menu, quick pick, dialog'lar, boş/hata/yükleniyor durumları, klavye kısayolları, TR/EN.
- **Golden:** desktop/tablet/phone × light/dark × temel ekranlar; tema değişimleri; yazı tipi ölçekleri.
- **Entegrasyon/FFI:** temp vault ile aç/kapat/yeniden adlandır/taşı/sil, arama/yeniden indeks, properties round-trip, wikilink/embed, kurtarma snapshot, plugin yükleme/çalıştırma.
- **Manuel/cihaz:** Linux Wayland/X11, Android gerçek cihaz/emülatör (klavye/IME, geri jesti, share, quick capture), Windows release CI; IME/dead-key ve pano.
- **Editör kabul seti:** `test/editor_acceptance/` fixture'ları (Türkçe metin, büyük not, tablolar, calloutlar, embed'ler, karışık işaretleyiciler, 2000 satır); her motor adayı ve final motor için çalıştırılır.

### 5.2 Performans bütçeleri

| Metrik | Hedef |
|---|---|
| İlk kare / soğuk açılış | < 1.5 sn (mevcut hedef; workspace restore dahil) |
| Editör girdi gecikmesi (2000 satır) | < 16 ms, 60 fps kaydırma |
| Quick switcher / command palette p95 | < 30 ms |
| Tipik arama p95 (10k not) | < 100 ms (10k yalnız onayla) |
| Sekme değiştirme | < 50 ms (keep-alive + görünür view) |
| 5 MB not | çökme yok, < 20 sn pipeline |
| Idle RSS (Linux release) | ölçülür, raporlanır; Electron seviyesine çıkmaz |

### 5.3 CI kapıları

- `flutter analyze --no-fatal-infos` 0 hata/uyarı; `dart run tool/check_l10n.dart`; `flutter test` (unit/widget/golden); `cargo fmt --check` + `cargo clippy --all-targets -- -D warnings` + `cargo test`; FRB binding drift; Linux/Windows/Android release build'leri main push'ta; `--release` AOT doğrulaması olmadan tag yok.

---

## 6. Riskler ve önlemler

| Risk | Etki | Önlem |
|---|---|---|
| Flutter'da Live Preview motoru olgun değil / seçilen paket yetersiz | Yüksek: editör deneyimi hedefin altında kalır | U0 spike'ı + objektif kabul seti; MIT lisanslı paketi fork/katkı; fallback yalnız editör için WebView+CM6 araştırması (Melih onayıyla) |
| Türkçe IME/dead-key ve pano sorunları | Yüksek | Motor seçiminde IME testi zorunlu; composition/selection testleri; Android/Linux cihaz testleri |
| Kapsam patlaması (Obsidian'ın 30+ çekirdek eklentisi, Canvas/Bases, tema/plugin ekosistemi) | Yüksek | Faz kapıları; ilk sürümde çekirdek günlük kullanım (U1–U5) zorunlu, Canvas/Bases/tema-CSS ayrı faz/karar; her faz ayrı PR |
| Görsel eşdeğerlik Flutter bileşenleriyle yakalanamaz | Orta | Token tabanlı custom bileşen kütüphanesi + golden matrisi + Obsidian CSS değerlerinden türetilmiş ölçüler; Flutter Material varsayılanlarından kaçınma |
| Drag-drop/split/sekme kenar durumları (kayıp durum, çökme) | Orta | Workspace v2 sürümleme + migration + bozuk JSON kurtarma; widget testleri; keep-alive sınırı |
| Performans/RAM artışı (çok sekme, zengin editör, preview) | Orta | Keep-alive politikası, lazy view oluşturma, 5 MB/2000 satır benchmark, release RSS ölçümü |
| Eklenti API kırılması / güvenlik | Orta | Mevcut QuickJS sandbox + capability modeli korunur; API versiyonlama; restricted mode; izin UI'ı; testler |
| CSS snippet/theme uyumu beklentisi | Düşük (karar verildi) | Obsidian ikili uyumu yok; Neomodern token tabanlı tema; CSS snippet/eklenti uyumu kapsam dışı; ileri sürümde tema token dosyaları |
| Mevcut Graphink özelliklerinin kaybı (Lens/Recall/ilişki grafiği) | Orta | Hepsi ViewRegistry üzerinden birinci sınıf görünüm; regression testleri; eski komut/kısayol/deep link uyumu |
| Zaman/limit | Yüksek | U0-U2 ilk değer; her faz commit/push; Melih onay noktaları; gerektiğinde kapsamı U8'e erteleme |

---

## 7. Melih kararları (2026-12-26) ve kalan onay noktaları

**Kesinleşen kararlar:**

1. **Obsidian eklenti/tema ikili uyumu gerekmez.** `.obsidian/plugins` JS/DOM eklentileri ve CSS snippet/tema dosyaları çalıştırılmaz; Graphink kendi güvenli eklenti API'si ve mevcut QuickJS sandbox'ıyla ilerler. Eklenti deneyimi ileri sürümde genişletilir; mevcut eklentiler ilk sürümde çalışmaya devam eder.
2. **Varsayılan görünüm Neomodern tasarım diline yakın:** Keskin Kontrastlı Araç (Monokrom + REC) token'ları korunur; Obsidian'ın düzeni, yoğunluğu ve etkileşimleri bu görsel dille uygulanır. Obsidian'ın mor/nötr teması taklit edilmez.
3. **Canvas/Bases ilk sürümde yok:** İleri sürüme bırakıldı.
4. **İlk sürüm kapsamı:** U0–U6 + U7 sertleştirme. Pop-out pencereler, Android widget/Quick Settings, Quick Capture/ses transkripsiyonu, Formatting Keyboard/Markdown Gamepad, gelişmiş plugin API'leri, tema pazarı/CSS snippets, Canvas/Bases, Note composer vb. ileri sürümlerde.
5. **Editör motoru:** Şimdi seçilmiyor; U0 spike'ı `livemd_flutter` ve `live_markdown_editor` adaylarını objektif kabul setiyle ölçer, sonucu ve öneriyi Melih'e sunar; U2'ye onaydan sonra geçilir. Varsayılan tercih saf Flutter/bağımlılık-hafif paket; WebView+CM6 yalnız kabul gate'leri düşerse ve Melih onaylarsa devreye girer.

**Kalan onay noktaları:**

- U0 çıkışında editör motoru spike raporu/önerisi onayı.
- İlk sürüm kapsamından çıkarılanlar listesinde Melih'in eklemek istediği bir madde var mı (özellikle Formatting Keyboard'un ilk sürüme alınması istenebilir).
- Uygulama moduna geçince bu planın vault'a (`projects/baglamsal-graf/`) kopyalanması.

---

## 8. Kaynaklar (araştırma dayanakları)

- Obsidian Help resmî deposu (İngilizce 186 doküman; klon: `obsidianmd/obsidian-help`): `User interface/Workspace.md`, `Tabs.md`, `Sidebar.md`, `Ribbon.md`, `Status bar.md`, `More options menu.md`, `Drag and drop.md`, `Settings.md`, `Appearance.md`, `Hotkeys.md`, `Editing and formatting/Views and editing mode.md`, `Properties.md`, `Editing shortcuts.md`, `Find and replace.md`, `Folding.md`, `Callouts.md`, `Attachments.md`, `Linking notes and files/Internal links.md`, `Aliases.md`, `Embed files.md`, `Plugins/File explorer.md`, `Search.md`, `Quick switcher.md`, `Command palette.md`, `Backlinks.md`, `Outgoing links.md`, `Outline.md`, `Tags view.md`, `Properties view.md`, `Bookmarks.md`, `Page preview.md`, `Workspaces.md`, `Graph view.md`, `Core plugins.md`, `Daily notes.md`, `Templates.md`, `Note composer.md`, `File recovery.md`, `Slash commands.md`, `Mobile app.md`, `Mobile/Navigation.md`, `Mobile/Keyboard.md`, `Mobile/Quick capture.md`, `Extending Obsidian/Themes.md`, `CSS snippets.md`, `Obsidian URI.md`, `Files and folders/Manage vaults.md`, `Manage notes.md`, `Getting started/*`.
  - Depo: https://github.com/obsidianmd/obsidian-help
  - Yardım: https://help.obsidian.md
- Obsidian Developer Documentation:
  - Workspace ağacı: https://docs.obsidian.md/plugins/ui/workspace
  - Views/ItemView: https://docs.obsidian.md/Plugins/User+interface/Views
  - Editor extensions/CodeMirror 6: https://docs.obsidian.md/Plugins/Editor/Editor+extensions
  - Decorations: https://docs.obsidian.md/Plugins/Editor/Decorations
  - CSS variables: https://docs.obsidian.md/Reference/CSS+variables/CSS+variables
  - Colors: https://docs.obsidian.md/Reference/CSS+variables/Foundations/Colors
  - Spacing: https://docs.obsidian.md/Reference/CSS+variables/Foundations/Spacing
  - Typography: https://docs.obsidian.md/Reference/CSS+variables/Foundations/Typography
  - About styling: https://docs.obsidian.md/css/about
  - Native interface: https://docs.obsidian.md/themes/native-interface
- Obsidian blog/forum: Live Preview update (2021-12-15), 1.0 Theme migration guide (2022-08-29), forum "live edit replace widgets" (2023-12-22).
- CodeMirror 6: System Guide https://codemirror.net/6/docs/guide , Decorations https://codemirror.net/examples/decoration , Reference https://codemirror.net/docs/ref
- Flutter editör adayları:
  - `livemd_flutter` 0.6.1: https://pub.dev/packages/livemd_flutter (MIT; repo https://github.com/sd0116baka/livemd-flutter)
  - `live_markdown_editor` 0.11.0: https://pub.dev/packages/live_markdown_editor (MIT; repo https://gitlab.com/am.elnaddar/live_markdown_editor)
  - `flutter_code_editor` 0.3.5: https://pub.dev/packages/flutter_code_editor
  - `super_editor` 0.2.7: https://pub.dev/packages/super_editor
- Graphink mevcut kod incelemesi: `lib/ui/workspace_shell.dart`, `lib/ui/note_drawer.dart`, `lib/ui/context_panel.dart`, `lib/ui/file_explorer.dart`, `lib/ui/search_overlay.dart`, `lib/ui/palette_overlay.dart`, `lib/ui/settings_screen.dart`, `lib/core/workspace_layout.dart`, `lib/state/workspace_controller.dart`, `rust/src/index/search.rs`, `docs/ARCHITECTURE.md`.

