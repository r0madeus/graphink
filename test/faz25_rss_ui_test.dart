import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/core/rss/rss.dart';
import 'package:locus/l10n/app_localizations.dart';
import 'package:locus/theme/app_theme.dart';
import 'package:locus/ui/rss_reader_view.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

Widget _wrapRssView(Widget child, {Size size = const Size(1280, 800)}) {
  return MediaQuery(
    data: MediaQueryData(size: size),
    child: MaterialApp(
      theme: AppTheme.dark(),
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  late Directory tempVault;

  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  setUp(() async {
    tempVault = await Directory.systemTemp.createTemp('locus_rss_ui_');
  });

  tearDown(() async {
    if (await tempVault.exists()) {
      await tempVault.delete(recursive: true);
    }
  });

  testWidgets(
    'Desktop 3-column RssReaderView renders Rich HTML by default, switches to Markdown, fetches full text, saves to vault, quotes, and plays podcast',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final client = MockClient((request) async {
        if (request.url.toString() == 'https://law.test/post-1') {
          return http.Response.bytes(
            utf8.encode('''
<html><body>
  <nav>Nav Noise</nav>
  <article>
    <h2>Full Article Heading</h2>
    <p>Detailed full-text paragraph fetched via Readability for rich HTML rendering.</p>
  </article>
</body></html>'''),
            200,
            headers: <String, String>{
              'content-type': 'text/html; charset=utf-8',
            },
          );
        }
        return http.Response('Not Found', 404);
      });

      final store = RssStore(vaultPath: tempVault.path, deviceId: 'desktop-1');
      final service = RssService(
        store: store,
        httpClient: client,
        clock: () => DateTime.utc(2026, 12, 28, 12, 0),
      );

      final feed = RssFeed(
        id: 'feed-law',
        title: 'Law & Tech',
        url: 'https://law.test/rss.xml',
        folder: 'Law',
      );
      final item = RssItem(
        id: 'item-law-1',
        feedId: feed.id,
        title: 'Constitutional Review Update',
        url: 'https://law.test/post-1',
        author: 'Melih',
        publishedAt: DateTime.utc(2026, 12, 28),
        summary: 'Short summary',
        contentHtml: '<p>Initial <strong>HTML</strong> body.</p>',
        contentMarkdown: 'Initial **HTML** body.',
        enclosure: const RssEnclosure(
          url: 'https://cdn.law.test/ep1.mp3',
          mimeType: 'audio/mpeg',
        ),
      );

      await tester.runAsync(() async {
        await store.saveFeeds(<RssFeed>[feed]);
        await store.saveFeedItems(feed.id, <RssItem>[item]);
      });

      String? openedExternal;
      String? openedSavedNote;
      String? quotedSnippet;
      String? playedAudioUrl;

      await tester.runAsync(() async {
        await tester.pumpWidget(
          _wrapRssView(
            RssReaderView(
              service: service,
              onOpenExternalUrl: (u) async => openedExternal = u,
              onOpenSavedNote: (path) => openedSavedNote = path,
              onQuoteToNote: (q) async => quotedSnippet = q,
              onPlayAudio: (_, enc) async => playedAudioUrl = enc.url,
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 120));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // 1. Select article -> Rich HTML (HtmlWidget) is default.
      await tester.runAsync(() async {
        await tester.tap(find.text('Constitutional Review Update'));
        await Future<void>.delayed(const Duration(milliseconds: 80));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byType(HtmlWidget), findsOneWidget);
      expect(find.byType(MarkdownBody), findsNothing);

      // 2. Podcast enclosure card plays audio via callback.
      await tester.tap(find.text('Play episode'));
      await tester.pump();
      expect(playedAudioUrl, 'https://cdn.law.test/ep1.mp3');

      // 3. Switch to Markdown preview and back to Rich HTML.
      await tester.tap(find.text('Markdown'));
      await tester.pump();
      expect(find.byType(MarkdownBody), findsOneWidget);
      expect(find.byType(HtmlWidget), findsNothing);

      await tester.tap(find.text('Rich HTML'));
      await tester.pump();
      expect(find.byType(HtmlWidget), findsOneWidget);

      // 4. Fetch full text updates HTML & Markdown.
      await tester.runAsync(() async {
        await tester.tap(find.text('Fetch full text'));
        await Future<void>.delayed(const Duration(milliseconds: 120));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        find.textContaining('Full Article Heading', findRichText: true),
        findsOneWidget,
      );

      // 5. Save to vault -> button transitions to Open note.
      await tester.runAsync(() async {
        await tester.tap(find.text('Save to vault'));
        await Future<void>.delayed(const Duration(milliseconds: 120));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Open note'), findsOneWidget);

      await tester.tap(find.text('Open note'));
      await tester.pump();
      expect(openedSavedNote, isNotNull);
      expect(openedSavedNote, startsWith('Inbox/RSS/2026-12-28 '));

      // 6. Quote to note opens dialog and emits formatted markdown quote.
      await tester.tap(find.text('Quote to note'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Insert quote'));
      await tester.pumpAndSettle();
      expect(quotedSnippet, contains('Constitutional Review Update'));
      expect(quotedSnippet, contains('https://law.test/post-1'));

      // 7. Open in browser calls external URL handler.
      await tester.tap(find.byTooltip('Open in browser'));
      await tester.pump();
      expect(openedExternal, 'https://law.test/post-1');
    },
  );

  testWidgets('Mobile 2-level RssReaderView navigates list <-> full-screen reader', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = RssStore(vaultPath: tempVault.path, deviceId: 'phone-1');
    final service = RssService(store: store);

    final feed = RssFeed(
      id: 'feed-m',
      title: 'Mobile Feed',
      url: 'https://m.test/rss',
    );
    final item = RssItem(
      id: 'item-m-1',
      feedId: feed.id,
      title: 'Mobile Article Title',
      contentHtml: '<p>Mobile readable body.</p>',
    );

    await tester.runAsync(() async {
      await store.saveFeeds(<RssFeed>[feed]);
      await store.saveFeedItems(feed.id, <RssItem>[item]);
    });

    await tester.runAsync(() async {
      await tester.pumpWidget(
        _wrapRssView(
          RssReaderView(service: service),
          size: const Size(412, 860),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Level 1: article list visible, reader not shown yet.
    expect(find.text('Mobile Article Title'), findsOneWidget);
    expect(find.byType(HtmlWidget), findsNothing);

    // Tap article -> Level 2 full-screen reader.
    await tester.runAsync(() async {
      await tester.tap(find.text('Mobile Article Title'));
      await Future<void>.delayed(const Duration(milliseconds: 80));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(HtmlWidget), findsOneWidget);

    // Tap back arrow -> returns to Level 1 article list.
    await tester.tap(find.byIcon(LucideIcons.arrowLeft));
    await tester.pump();
    expect(find.byType(HtmlWidget), findsNothing);
    expect(find.text('Mobile Article Title'), findsOneWidget);
  });
}
