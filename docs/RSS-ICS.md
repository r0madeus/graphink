# RSS, Readability and ICS parsing (Rust core)

Feed/HTML/calendar parsing runs in the Rust core (`rust/src/feeds/`), while
HTTP fetching, storage, UI and URL query policy stay in Dart.

## Rust modules
- `feeds/parser.rs` — RSS 2.0, RSS 1.0 (RDF), Atom 1.0 and JSON Feed 1.1
  parsing; HTML `<link rel="alternate">` + YouTube channel feed discovery;
  RFC 822 / ISO 8601 date parsing (UTC epoch ms); stable item ID generation
  (`guid` → canonical URL → fallback hash) and entity decoding.
- `feeds/readability.rs` — boilerplate removal (`script/style/nav/header/footer/
  aside/form`), `<article>`/`<main>`/body/main-container scoring and
  HTML→Markdown conversion (headings, lists, tables, blockquotes, fenced code,
  images/links URL resolution, entities).
- `feeds/ics.rs` — RFC 5545 unfolding, VEVENT field/parameter parsing
  (`DTSTART/DTEND/SUMMARY/DESCRIPTION/LOCATION/UID/RRULE`, `VALUE=DATE`), event
  ID hashing, plus writer with escaping and 75-octet line folding.
- `api/syndication_api.rs` — sync FRB endpoints used by Dart facades.

## Flutter facades
- `lib/core/rss/rss_parser.dart` — `RssParser.parse`, `discoverFeedsFromHtml`,
  `parseFeedDate` delegate to Rust; XML attribute/entity helpers stay available.
- `lib/core/rss/rss_readability.dart` — `extractMainContentHtml`,
  `htmlToMarkdown`, `extractMarkdownFromPage`.
- `lib/core/calendar/calendar_ics.dart` — `IcsCodec.parse`/`build`; recurrence
  parsing stays in `CalendarRecurrence.parseRRule`.

## Scope boundaries
- HTTP (`rss_service.dart`, `http` package), conditional GET/ETag caching,
  vault/native storage, RSS rules/digests/image archiving and calendar UI stay
  in Dart.
- The static readability regex set is pre-compiled during `LocusCore`
  initialization (`rss_warm_up`) so first use does not pay compilation cost.
- Known limitation: Rust uses regex-based HTML extraction (no full DOM parser)
  to preserve existing RSS/Readability behavior and dependencies.
