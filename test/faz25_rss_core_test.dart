import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/core/rss/rss.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  group('RssParser — Multi-format & Discovery', () {
    test('parses RSS 2.0 with CDATA, podcast enclosure, and deduplicates', () {
      const rss2Xml = '''
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:content="http://purl.org/rss/1.0/modules/content/" xmlns:dc="http://purl.org/dc/elements/1.1/">
  <channel>
    <title>Hukuk &amp; Teknoloji Podcast</title>
    <link>https://example.org</link>
    <description>Haftalık değerlendirmeler</description>
    <item>
      <title><![CDATA[Anayasa Mahkemesi Yeni Kararı]]></title>
      <link>https://example.org/posts/aym-karari?utm_source=rss&amp;id=42</link>
      <guid isPermaLink="false">aym-42</guid>
      <dc:creator>Melih</dc:creator>
      <pubDate>Mon, 28 Dec 2026 09:30:00 +0300</pubDate>
      <category>Hukuk</category>
      <description><![CDATA[<p>Kısa özet <strong>önemli</strong>.</p>]]></description>
      <content:encoded><![CDATA[<h2>Detay</h2><p>Tam metin paragrafı.</p>]]></content:encoded>
      <enclosure url="https://cdn.example.org/ep42.mp3" length="12345678" type="audio/mpeg"/>
    </item>
    <item>
      <title>Duplicate GUID Item</title>
      <guid>aym-42</guid>
      <link>https://example.org/posts/aym-karari</link>
    </item>
  </channel>
</rss>
''';

      final parsed = RssParser.parse(
        raw: rss2Xml,
        feedId: 'feed-1',
        feedUrl: 'https://example.org/rss.xml',
      );

      expect(parsed.format, 'rss2');
      expect(parsed.title, 'Hukuk & Teknoloji Podcast');
      expect(parsed.siteUrl, 'https://example.org');
      expect(parsed.items, hasLength(1));

      final item = parsed.items.first;
      expect(item.title, 'Anayasa Mahkemesi Yeni Kararı');
      expect(item.author, 'Melih');
      expect(item.publishedAt, DateTime.utc(2026, 12, 28, 6, 30));
      expect(item.categories, ['Hukuk']);
      expect(item.enclosure, isNotNull);
      expect(item.enclosure!.isAudio, isTrue);
      expect(item.enclosure!.url, 'https://cdn.example.org/ep42.mp3');
      expect(item.enclosure!.lengthBytes, 12345678);
    });

    test('parses RSS 1.0 (RDF)', () {
      const rdfXml = '''
<?xml version="1.0"?>
<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
         xmlns="http://purl.org/rss/1.0/"
         xmlns:dc="http://purl.org/dc/elements/1.1/">
  <channel rdf:about="https://rdf.example.org/">
    <title>RDF Journal</title>
    <link>https://rdf.example.org/</link>
    <description>Classic RDF feed</description>
  </channel>
  <item rdf:about="https://rdf.example.org/1">
    <title>First RDF Entry</title>
    <link>https://rdf.example.org/1</link>
    <dc:creator>Ada</dc:creator>
    <dc:date>2026-12-27T14:00:00Z</dc:date>
    <description>RDF summary text</description>
  </item>
</rdf:RDF>
''';

      final parsed = RssParser.parse(raw: rdfXml, feedId: 'rdf-1');
      expect(parsed.format, 'rdf');
      expect(parsed.title, 'RDF Journal');
      expect(parsed.items, hasLength(1));
      expect(parsed.items.first.author, 'Ada');
      expect(parsed.items.first.publishedAt, DateTime.utc(2026, 12, 27, 14));
    });

    test('parses Atom 1.0 (GitHub / YouTube style)', () {
      const atomXml = '''
<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
  <title>Locus Releases</title>
  <link rel="alternate" href="https://github.com/r0madeus/locus"/>
  <entry>
    <id>tag:github.com,2026:Release/v0.10.0</id>
    <title>v0.10.0 — Modular Backbone</title>
    <link rel="alternate" href="https://github.com/r0madeus/locus/releases/tag/v0.10.0"/>
    <link rel="enclosure" href="https://example.org/demo.m4a" type="audio/mp4" length="9000"/>
    <author><name>r0madeus</name></author>
    <updated>2026-12-28T07:00:00Z</updated>
    <category term="release" label="Release"/>
    <content type="html">&lt;p&gt;Keep mode &amp;amp; PDF viewer.&lt;/p&gt;</content>
  </entry>
</feed>
''';

      final parsed = RssParser.parse(raw: atomXml, feedId: 'atom-1');
      expect(parsed.format, 'atom');
      expect(parsed.title, 'Locus Releases');
      expect(parsed.items, hasLength(1));
      final item = parsed.items.first;
      expect(item.title, 'v0.10.0 — Modular Backbone');
      expect(item.author, 'r0madeus');
      expect(item.categories, ['Release']);
      expect(item.enclosure?.isAudio, isTrue);
      expect(item.contentHtml, '<p>Keep mode &amp; PDF viewer.</p>');
    });

    test('parses JSON Feed 1.1', () {
      final jsonFeed = jsonEncode(<String, dynamic>{
        'version': 'https://jsonfeed.org/version/1.1',
        'title': 'Dev Notes JSON',
        'home_page_url': 'https://devnotes.example.org',
        'items': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'json-1',
            'url': 'https://devnotes.example.org/post-1',
            'title': 'Local-First Architecture',
            'content_html': '<p>Plain files win.</p>',
            'date_published': '2026-12-28T05:00:00Z',
            'authors': <Map<String, dynamic>>[
              <String, dynamic>{'name': 'Melih'},
            ],
            'tags': <String>['local-first', 'rust'],
          },
        ],
      });

      final parsed = RssParser.parse(raw: jsonFeed, feedId: 'json-feed');
      expect(parsed.format, 'json');
      expect(parsed.title, 'Dev Notes JSON');
      expect(parsed.items, hasLength(1));
      expect(parsed.items.first.categories, ['local-first', 'rust']);
      expect(parsed.items.first.author, 'Melih');
    });

    test('discovers RSS/Atom links from HTML and YouTube channel URLs', () {
      const html = '''
<!doctype html>
<html>
  <head>
    <link rel="stylesheet" href="/style.css"/>
    <link rel="alternate" type="application/rss+xml" title="Blog RSS" href="/feed.xml"/>
    <link href="https://example.org/atom.xml" type="application/atom+xml" rel="alternate" title="Atom"/>
  </head>
  <body>Hello</body>
</html>
''';
      final links = RssParser.discoverFeedsFromHtml(
        html: html,
        pageUrl: 'https://example.org/blog/index.html',
      );
      expect(links, hasLength(2));
      expect(links[0].url, 'https://example.org/feed.xml');
      expect(links[0].title, 'Blog RSS');
      expect(links[1].url, 'https://example.org/atom.xml');

      final ytLinks = RssParser.discoverFeedsFromHtml(
        html: '<html></html>',
        pageUrl: 'https://www.youtube.com/channel/UC1234567890',
      );
      expect(
        ytLinks.first.url,
        'https://www.youtube.com/feeds/videos.xml?channel_id=UC1234567890',
      );
    });
  });

  group('RssOpml — Import & Export', () {
    test('round-trips foldered subscriptions with special XML characters', () {
      final original = <RssFeed>[
        RssFeed(
          id: RssFingerprint.feedId('https://hukuk.example.org/rss'),
          title: 'Resmî Gazete & İçtihat',
          url: 'https://hukuk.example.org/rss',
          siteUrl: 'https://hukuk.example.org',
          folder: 'Hukuk',
        ),
        RssFeed(
          id: RssFingerprint.feedId('https://tech.example.org/atom.xml'),
          title: 'Tech "Weekly"',
          url: 'https://tech.example.org/atom.xml',
        ),
      ];

      final exported = RssOpml.export(original);
      final parsed = RssOpml.parse(exported);

      expect(parsed, hasLength(2));
      final hukuk = parsed.firstWhere((f) => f.folder == 'Hukuk');
      expect(hukuk.title, 'Resmî Gazete & İçtihat');
      expect(hukuk.url, 'https://hukuk.example.org/rss');
      expect(hukuk.siteUrl, 'https://hukuk.example.org');

      final tech = parsed.firstWhere((f) => f.folder.isEmpty);
      expect(tech.title, 'Tech "Weekly"');
    });
  });

  group('RssReadability — Extraction & HTML to Markdown', () {
    test('strips nav/script/footer and converts article HTML to clean Markdown', () {
      const pageHtml = '''
<!doctype html>
<html>
  <head><title>Ignored</title><style>.ad{display:none}</style></head>
  <body>
    <nav><a href="/">Home</a><a href="/about">About</a></nav>
    <article>
      <h1>Anayasa Yargısında Güncel Yaklaşım</h1>
      <p>Bu makalede <strong>temel haklar</strong> ve <em>ölçülülük</em> ilkesi incelenmektedir. Karar sayısı 2026&rsquo;da arttı.</p>
      <blockquote><p>Hukuk devleti öngörülebilirliği gerektirir.</p></blockquote>
      <ul>
        <li>Birinci <a href="/kaynak">kaynak</a></li>
        <li>İkinci madde</li>
      </ul>
      <pre><code class="language-dart">final x = 42;</code></pre>
      <table>
        <tr><th>İlke</th><th>Durum</th></tr>
        <tr><td>Ölçülülük</td><td>Aktif</td></tr>
      </table>
      <p><img src="/img/diagram.png" alt="Şema"/></p>
    </article>
    <footer>Copyright 2026</footer>
    <script>alert("noise")</script>
  </body>
</html>
''';

      final md = RssReadability.extractMarkdownFromPage(
        pageHtml,
        baseUrl: 'https://example.org/articles/1',
      );

      expect(md, contains('# Anayasa Yargısında Güncel Yaklaşım'));
      expect(md, contains('**temel haklar**'));
      expect(md, contains('*ölçülülük*'));
      expect(md, contains('2026’da'));
      expect(md, contains('> Hukuk devleti öngörülebilirliği gerektirir.'));
      expect(md, contains('- Birinci [kaynak](https://example.org/kaynak)'));
      expect(md, contains('```dart\nfinal x = 42;\n```'));
      expect(md, contains('| İlke | Durum |'));
      expect(md, contains('![Şema](https://example.org/img/diagram.png)'));
      expect(md, isNot(contains('Copyright 2026')));
      expect(md, isNot(contains('alert("noise")')));
    });
  });

  group('RssStore — Syncthing/Git Conflict-Free Multi-Device State', () {
    late Directory tempVault;

    setUp(() async {
      tempVault = await Directory.systemTemp.createTemp('locus_rss_store_');
    });

    tearDown(() async {
      if (await tempVault.exists()) {
        await tempVault.delete(recursive: true);
      }
    });

    test('merges append-only state logs from desktop and phone via LWW', () async {
      final desktopStore = RssStore(
        vaultPath: tempVault.path,
        deviceId: 'fedora-laptop',
      );
      final phoneStore = RssStore(
        vaultPath: tempVault.path,
        deviceId: 'android-phone',
      );

      await desktopStore.appendStateEvent(
        const RssStateEvent(
          itemId: 'item-1',
          field: 'read',
          value: true,
          timestampMs: 1000,
          deviceId: 'fedora-laptop',
        ),
      );
      await phoneStore.appendStateEvent(
        const RssStateEvent(
          itemId: 'item-1',
          field: 'starred',
          value: true,
          timestampMs: 1500,
          deviceId: 'android-phone',
        ),
      );
      // Phone later marks item-1 unread (higher timestamp wins).
      await phoneStore.appendStateEvent(
        const RssStateEvent(
          itemId: 'item-1',
          field: 'read',
          value: false,
          timestampMs: 2000,
          deviceId: 'android-phone',
        ),
      );

      final merged = await desktopStore.loadMergedItemStates();
      expect(merged['item-1']?.isRead, isFalse);
      expect(merged['item-1']?.isStarred, isTrue);

      // Compaction only touches own device log and preserves latest state.
      await phoneStore.compactOwnStateLog();
      final afterCompact = await desktopStore.loadMergedItemStates();
      expect(afterCompact['item-1']?.isRead, isFalse);
      expect(afterCompact['item-1']?.isStarred, isTrue);
    });
  });

  group('RssService — Fetcher, Rules, Vault Export, Digest & Image Archive', () {
    late Directory tempVault;

    setUp(() async {
      tempVault = await Directory.systemTemp.createTemp('locus_rss_svc_');
    });

    tearDown(() async {
      if (await tempVault.exists()) {
        await tempVault.delete(recursive: true);
      }
    });

    test('discovers feed, handles ETag 304, isolates errors, and runs rules', () async {
      var feedRequestCount = 0;
      final client = MockClient((request) async {
        final url = request.url.toString();
        if (url == 'https://hukuk.test') {
          return http.Response(
            '<html><head><link rel="alternate" type="application/rss+xml" href="/feed.xml"/></head></html>',
            200,
            headers: <String, String>{'content-type': 'text/html'},
          );
        }
        if (url == 'https://hukuk.test/feed.xml') {
          feedRequestCount++;
          if (request.headers['If-None-Match'] == '"v2"') {
            return http.Response('', 304);
          }
          if (feedRequestCount == 1) {
            return http.Response.bytes(
              utf8.encode('''
<rss version="2.0"><channel>
  <title>Hukuk Gündemi</title>
  <link>https://hukuk.test</link>
  <item>
    <guid>g-1</guid>
    <title>İlk Haber</title>
    <link>https://hukuk.test/1</link>
    <description>Genel duyuru</description>
  </item>
</channel></rss>'''),
              200,
              headers: <String, String>{
                'content-type': 'application/rss+xml; charset=utf-8',
                'etag': '"v1"',
              },
            );
          }
          return http.Response.bytes(
            utf8.encode('''
<rss version="2.0"><channel>
  <title>Hukuk Gündemi</title>
  <link>https://hukuk.test</link>
  <item>
    <guid>g-1</guid>
    <title>İlk Haber</title>
    <link>https://hukuk.test/1</link>
    <description>Genel duyuru</description>
  </item>
  <item>
    <guid>g-2</guid>
    <title>Anayasa Mahkemesi İfade Özgürlüğü Kararı</title>
    <link>https://hukuk.test/2</link>
    <pubDate>Mon, 28 Dec 2026 08:00:00 +0000</pubDate>
    <description><![CDATA[<p>Önemli içtihat özeti.</p>]]></description>
  </item>
</channel></rss>'''),
            200,
            headers: <String, String>{
              'content-type': 'application/rss+xml; charset=utf-8',
              'etag': '"v2"',
            },
          );
        }
        if (url == 'https://broken.test/rss') {
          return http.Response('Server Error', 500);
        }
        return http.Response('Not Found', 404);
      });

      final store = RssStore(vaultPath: tempVault.path, deviceId: 'test-dev');
      final service = RssService(
        store: store,
        httpClient: client,
        clock: () => DateTime.utc(2026, 12, 28, 10, 0),
      );

      // 1. Add via plain site URL -> automatic discovery.
      final feed = await service.addFeed(
        'https://hukuk.test',
        folder: 'Hukuk',
        autoSaveMode: RssAutoSaveMode.ruleBased,
      );
      expect(feed.url, 'https://hukuk.test/feed.xml');
      expect(feed.etag, '"v1"');

      // Add a broken feed manually to verify error isolation in refreshAll.
      await store.saveFeeds(<RssFeed>[
        feed,
        RssFeed(
          id: RssFingerprint.feedId('https://broken.test/rss'),
          title: 'Broken',
          url: 'https://broken.test/rss',
        ),
      ]);

      // Configure regex rule for AYM / Yargıtay.
      await store.saveRules(<RssRule>[
        const RssRule(
          id: 'rule-aym',
          name: 'AYM & Yargıtay',
          pattern: 'Anayasa Mahkemesi|Yargıtay',
          isRegex: true,
          folderFilter: 'Hukuk',
          targetFolder: 'Hukuk/Gündem',
          tags: <String>['rss', 'içtihat'],
          action: RssRuleAction.saveNote,
        ),
      ]);

      // 2. Refresh all -> broken feed errors out, hukuk feed fetches v2 & auto-saves g-2.
      final batch = await service.refreshAll();
      final brokenRes = batch.firstWhere((r) => r.feedId != feed.id);
      expect(brokenRes.isOk, isFalse);

      final hukukRes = batch.firstWhere((r) => r.feedId == feed.id);
      expect(hukukRes.isOk, isTrue);
      expect(hukukRes.newItemCount, 1);
      expect(hukukRes.autoSavedPaths, hasLength(1));

      final savedRelPath = hukukRes.autoSavedPaths.first;
      expect(savedRelPath, startsWith('Hukuk/Gündem/2026-12-28 '));
      final savedContent = await File(
        p.join(tempVault.path, savedRelPath),
      ).readAsString();
      expect(savedContent, contains('source: rss'));
      expect(savedContent, contains('  - içtihat'));
      expect(savedContent, contains('Önemli içtihat özeti.'));

      // 3. Subsequent refresh sends If-None-Match: "v2" and gets 304 Not Modified.
      final res304 = await service.refreshFeed(feed.id);
      expect(res304.notModified, isTrue);
      expect(res304.newItemCount, 0);
    });

    test('supports starToVault, idempotent Daily Digest, full-text & offline image archive', () async {
      final fakePngBytes = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
      final client = MockClient((request) async {
        final url = request.url.toString();
        if (url == 'https://blog.test/article-1') {
          return http.Response.bytes(
            utf8.encode('''
<html><body>
  <nav>Menu</nav>
  <article>
    <h1>Tam Metin Başlık</h1>
    <p>Bu yazı yerel görsel arşivini test etmek için yeterince uzun bir paragraftır ve Readability tarafından seçilmelidir.</p>
    <p><img src="https://cdn.blog.test/pic.png" alt="Kapak"/></p>
  </article>
</body></html>'''),
            200,
            headers: <String, String>{
              'content-type': 'text/html; charset=utf-8',
            },
          );
        }
        if (url == 'https://cdn.blog.test/pic.png') {
          return http.Response.bytes(
            fakePngBytes,
            200,
            headers: <String, String>{'content-type': 'image/png'},
          );
        }
        return http.Response('Not Found', 404);
      });

      final store = RssStore(vaultPath: tempVault.path, deviceId: 'dev-1');
      final service = RssService(
        store: store,
        httpClient: client,
        clock: () => DateTime.utc(2026, 12, 28, 12, 0),
      );

      final feed = RssFeed(
        id: 'blog-1',
        title: 'Blog',
        url: 'https://blog.test/rss.xml',
        autoSaveMode: RssAutoSaveMode.starToVault,
        fetchFullText: true,
        downloadImages: true,
      );
      final item = RssItem(
        id: 'item-img-1',
        feedId: feed.id,
        title: 'Offline Görsel Testi',
        url: 'https://blog.test/article-1',
        publishedAt: DateTime.utc(2026, 12, 28),
        summary: 'Kısa özet',
      );
      await store.saveFeeds(<RssFeed>[feed]);
      await store.saveFeedItems(feed.id, <RssItem>[item]);

      // Star -> triggers full-text fetch + image download + vault export.
      final savedPath = await service.setStarred(
        item,
        isStarred: true,
        feed: feed,
      );
      expect(savedPath, isNotNull);
      final md = await File(p.join(tempVault.path, savedPath!)).readAsString();
      expect(md, contains('# Offline Görsel Testi'));
      expect(md, contains('Tam Metin Başlık'));
      expect(md, contains('![[attachments/rss/'));

      final imgDir = Directory(p.join(tempVault.path, 'attachments', 'rss'));
      expect(await imgDir.exists(), isTrue);
      final downloaded = await imgDir.list().toList();
      expect(downloaded, hasLength(1));

      // Idempotent saveItemToVault returns same path without duplicating.
      final secondSave = await service.saveItemToVault(item, feed: feed);
      expect(secondSave, savedPath);

      // Idempotent Daily Digest.
      final digestPath1 = await service.appendToDailyDigest(item, feed: feed);
      final digestPath2 = await service.appendToDailyDigest(item, feed: feed);
      expect(digestPath1, digestPath2);
      final digestText = await File(
        p.join(tempVault.path, digestPath1),
      ).readAsString();
      expect(
        RegExp(r'<!-- rss:item-img-1 -->').allMatches(digestText).length,
        1,
      );
    });
  });
}
