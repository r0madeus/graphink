# Spellcheck

Locus uses an offline, local-only spellchecker implemented in the Rust core.

## Engine and dictionaries
- **Engine:** `ferrolex =0.8.0` (pure Rust Hunspell-compatible engine, Apache-2.0;
  no native `libhunspell` dependency). The engine lives in
  `rust/src/spellcheck/mod.rs` and is warmed lazily via
  `spellcheck_load_default` on the Rust worker pool.
- **Turkish (`tr_TR`):** Hunspell `index.aff.gz` + `index.dic.gz` from
  `wooorm/dictionaries` `dictionary-tr` v2.0.0 (MIT, Harun Reşit Zafer),
  stored gzip-compressed under `assets/spellcheck/tr_TR/` with `LICENSES.txt`,
  compiled into the Rust library via `include_bytes!` and decompressed lazily
  with `flate2` on first load (not duplicated in the Flutter asset bundle).
  Handles Turkish suffix chains (`kitaplarımızdan`, `yapabileceklerimizden`),
  consonant softening (`ağacı`) and apostrophe forms (`Türkiye'nin`,
  `İstanbul'a`).
- **English (`en_US`):** Hunspell `index.aff.gz` + `index.dic.gz` from
  `wooorm/dictionaries` `dictionary-en` v4.0.0 (`MIT AND BSD` / SCOWL, Kevin
  Atkinson & SCOWL contributors), stored gzip-compressed under
  `assets/spellcheck/en_US/` with `LICENSES.txt` and `LICENSE.txt`, compiled
  into the Rust library via `include_bytes!` and decompressed lazily with
  `flate2` on first load. Handles English morphology (`constitutional`,
  `unconstitutionally`, `running`), contractions (`don't`, `doesn't`),
  possessives (`court's`) and academic/legal vocabulary (`jurisdiction`).

## Flutter service
`LocalSpellCheckService` (`lib/core/spellcheck_service.dart`) is a thin facade:
- `ensureLoaded()` preloads the Rust engine asynchronously.
- `isKnownWord`, `suggestionsFor`, `checkText` and Flutter
  `fetchSpellCheckSuggestions` call sync Rust FFI after preload.
- Markdown-aware checking skips frontmatter, fenced code, inline code, links,
  wikilinks, URLs, tags and HTML tags; results carry UTF-16 offsets and up to
  five suggestions per unique word.
- Active languages (`tr_TR`, `en_US`) are selected in Settings and persisted in
  `.locus/settings.json` as `spellcheckLanguages`. A word is accepted when it
  is valid in any active language; suggestions come from the active languages
  (Turkish-first for words containing Turkish characters).
- Personal words are persisted in `.locus/spellcheck.json`
  (`{"version":1,"words":{"tr_TR":[...],"en_US":[...]}}`), synced with the
  vault, and loaded on vault open. The manual spellcheck dialog can add a word.
- The source editor and Live Preview (`livemd_flutter` local fork, MIT) both
  receive `SpellCheckConfiguration` when spellcheck is enabled.
- The old 12,000-character / 80-issue cutoffs were removed; scanning and
  suggestions are handled in Rust.
