#!/usr/bin/env python3
"""Builds a compact offline dictionary data pack from Open English WordNet.

Usage:
  python3 tool/build_dictionary.py --oewn-dir /path/to/english-wordnet-json/src/yaml \
      --out assets/dictionaries/en --edition 2026

Input is the official Open English WordNet JSON export (the `src/yaml`
directory of `english-wordnet-<edition>-json.zip`). Output is a directory of
per-bucket binary packs (`dict/<bucket>.dict.gz`), a shared irregular-form
alias map (`aliases.json.gz`), a `manifest.json`, and attribution/LICENSE
files. Bucketing keeps runtime memory low: a lookup only decompresses the
letter bucket it needs.

Binary layout of one bucket pack (little-endian), format version 1:
  header: magic "LCTD", u16 version, u16 flags, u32 entryCount,
          u32 indexBase, u32 recordsBase
  u32 offsets[entryCount]   (relative to indexBase)
  index records             (sorted by key, UTF-8 lowercase)
    u16 keyLen, key bytes, u32 recOff, u32 recLen
  records                   (relative to recordsBase)
    u16 wordLen, word bytes, u8 groupCount,
    group: u8 posCode, u16 senseCount,
      sense: u16 defLen, def bytes, u8 exampleCount,
             [u16 exLen, ex bytes], u8 synonymCount, [u16 synLen, syn bytes]
"""

from __future__ import annotations

import argparse
import gzip
import hashlib
import json
import struct
import sys
from pathlib import Path

MAGIC = b"LCTD"
FORMAT_VERSION = 1
SOURCE_NAME = "Open English WordNet"
SOURCE_URL = "https://en-word.net/"
SOURCE_REPO = "https://github.com/globalwordnet/english-wordnet"
LICENSE_NAME = "CC BY 4.0"
MAX_EXAMPLES = 2
MAX_SYNONYMS = 6
POS_ORDER = ("n", "v", "a", "r")


def bucket_for(key: str) -> str:
    first = key[:1]
    if len(first) == 1 and "a" <= first <= "z":
        return first
    return "_"


def normalize_pos(raw: str) -> str | None:
    base = raw.split("-", 1)[0]
    if base in ("n", "v", "r"):
        return base
    if base in ("a", "s"):
        return "a"
    return None


def load_json_dir(base: Path):
    entries: dict[str, dict] = {}
    synsets: dict[str, dict] = {}
    for path in sorted(base.glob("*.json")):
        name = path.name
        if name == "frames.json":
            continue
        with path.open(encoding="utf-8") as fh:
            data = json.load(fh)
        if name.startswith("entries-"):
            for word, payload in data.items():
                entries.setdefault(word, {}).update(payload)
        else:
            synsets.update(data)
    return entries, synsets


def build_records(entries: dict[str, dict], synsets: dict[str, dict]):
    """Returns (headwords, aliases): headwords maps a lowercase key to
    (display_word, {pos: [sense...]}); aliases maps irregular form -> lemma."""
    raw: dict[str, dict] = {}
    aliases: dict[str, str] = {}

    for word, payload in entries.items():
        key = " ".join(word.split()).lower()
        if not key:
            continue
        by_pos: dict[str, list] = {}
        forms: list[str] = []
        for raw_pos, info in payload.items():
            pos = normalize_pos(raw_pos)
            if pos is None:
                continue
            forms.extend(info.get("form", []))
            for sense in info.get("sense", []):
                synset = synsets.get(sense.get("synset", ""))
                if not synset:
                    continue
                defs = [
                    " ".join(str(d).split())
                    for d in synset.get("definition", [])
                    if str(d).strip()
                ]
                if not defs:
                    continue
                definition = "; ".join(defs)
                if len(definition) > 2000:
                    definition = definition[:2000]
                examples = [
                    " ".join(str(e).split())
                    for e in synset.get("example", [])
                    if str(e).strip()
                ][:MAX_EXAMPLES]
                synonyms = []
                seen_syn = set()
                for member in synset.get("members", []):
                    member_clean = " ".join(str(member).split())
                    ml = member_clean.lower()
                    if not member_clean or ml == key or ml in seen_syn:
                        continue
                    seen_syn.add(ml)
                    synonyms.append(member_clean)
                    if len(synonyms) >= MAX_SYNONYMS:
                        break
                sense_tuple = (definition, tuple(examples), tuple(synonyms))
                bucket = by_pos.setdefault(pos, [])
                if sense_tuple not in bucket:
                    bucket.append(sense_tuple)
        if not by_pos:
            continue
        for form in forms:
            fkey = " ".join(str(form).split()).lower()
            if fkey and fkey != key:
                aliases.setdefault(fkey, key)
        display = " ".join(word.split())
        existing = raw.get(key)
        if existing is None:
            raw[key] = {"word": display, "by_pos": by_pos}
        else:
            if existing["word"] != key and display == key:
                existing["word"] = display
            for pos, senses in by_pos.items():
                bucket = existing["by_pos"].setdefault(pos, [])
                for sense in senses:
                    if sense not in bucket:
                        bucket.append(sense)

    # Aliases only matter when the form is not itself a headword.
    aliases = {
        form: key
        for form, key in aliases.items()
        if form not in raw and key in raw
    }
    return raw, aliases


def encode_record(word: str, by_pos: dict[str, list]) -> bytes:
    out = bytearray()
    word_bytes = word.encode("utf-8")
    out += struct.pack("<H", len(word_bytes)) + word_bytes
    groups = [(pos, by_pos[pos]) for pos in POS_ORDER if pos in by_pos]
    out += struct.pack("<B", len(groups))
    for pos, senses in groups:
        out += struct.pack("<BH", ord(pos), len(senses))
        for definition, examples, synonyms in senses:
            dbytes = definition.encode("utf-8")
            out += struct.pack("<H", len(dbytes)) + dbytes
            out += struct.pack("<B", len(examples))
            for ex in examples:
                eb = ex.encode("utf-8")
                out += struct.pack("<H", len(eb)) + eb
            out += struct.pack("<B", len(synonyms))
            for syn in synonyms:
                sb = syn.encode("utf-8")
                out += struct.pack("<H", len(sb)) + sb
    return bytes(out)


def encode_pack(raw: dict, keys: list[str]) -> bytes:
    record_blob = bytearray()
    index_records = bytearray()
    offsets: list[int] = []
    for key in keys:
        word = raw[key]["word"]
        blob = encode_record(word, raw[key]["by_pos"])
        rec_off = len(record_blob)
        record_blob += blob
        offsets.append(len(index_records))
        kb = key.encode("utf-8")
        index_records += struct.pack("<H", len(kb)) + kb + struct.pack(
            "<II", rec_off, len(blob)
        )
    header_size = 20
    index_base = header_size + 4 * len(keys)
    records_base = index_base + len(index_records)
    header = MAGIC + struct.pack(
        "<HHIII", FORMAT_VERSION, 0, len(keys), index_base, records_base
    )
    return (
        header
        + struct.pack(f"<{len(keys)}I", *offsets)
        + bytes(index_records)
        + bytes(record_blob)
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--oewn-dir",
        required=True,
        help="Extracted OEWN JSON export directory (contains entries-*.json).",
    )
    parser.add_argument(
        "--out", required=True, help="Output pack directory (e.g. assets/dictionaries/en)."
    )
    parser.add_argument(
        "--edition",
        default="2026",
        help="OEWN edition label (default: 2026).",
    )
    parser.add_argument(
        "--language", default="en", help="Language code for the pack (default: en)."
    )
    parser.add_argument(
        "--name", default="English", help="Human readable language name."
    )
    args = parser.parse_args()

    out_dir = Path(args.out)
    dict_dir = out_dir / "dict"
    dict_dir.mkdir(parents=True, exist_ok=True)
    for stale in dict_dir.glob("*.dict.gz"):
        stale.unlink()

    entries, synsets = load_json_dir(Path(args.oewn_dir))
    raw, aliases = build_records(entries, synsets)

    buckets: dict[str, list[str]] = {}
    for key in sorted(raw):
        buckets.setdefault(bucket_for(key), []).append(key)

    language = args.language
    pack_id = f"{language}-oewn-{args.edition}"
    total_senses = sum(
        len(senses)
        for entry in raw.values()
        for senses in entry["by_pos"].values()
    )
    bucket_meta = {}
    total_bytes = 0
    total_compressed = 0
    template_rel = f"dict/{{bucket}}.dict.gz"
    for bucket, keys in sorted(buckets.items()):
        pack = encode_pack(raw, keys)
        gz = gzip.compress(pack, compresslevel=9, mtime=0)
        (dict_dir / f"{bucket}.dict.gz").write_bytes(gz)
        bucket_meta[bucket] = {
            "entries": len(keys),
            "bytes": len(pack),
            "compressedBytes": len(gz),
            "sha256": hashlib.sha256(gz).hexdigest(),
        }
        total_bytes += len(pack)
        total_compressed += len(gz)

    aliases_payload = json.dumps(
        aliases, ensure_ascii=False, separators=(",", ":"), sort_keys=True
    ).encode("utf-8")
    aliases_gz = gzip.compress(aliases_payload, compresslevel=9, mtime=0)
    (out_dir / "aliases.json.gz").write_bytes(aliases_gz)

    manifest = {
        "format": FORMAT_VERSION,
        "id": pack_id,
        "language": language,
        "name": args.name,
        "sourceName": f"{SOURCE_NAME} {args.edition}",
        "sourceUrl": SOURCE_URL,
        "license": LICENSE_NAME,
        "attribution": (
            f"{SOURCE_NAME} {args.edition}, The Open English WordNet Team "
            f"({SOURCE_URL}), {LICENSE_NAME}; derived from Princeton WordNet "
            "(WordNet License)."
        ),
        "layout": "buckets",
        "basePath": f"assets/dictionaries/{language}/",
        "bucketAssetTemplate": template_rel,
        "aliasesAsset": "aliases.json.gz",
        "compressed": True,
        "bytes": total_bytes + len(aliases_payload),
        "compressedBytes": total_compressed + len(aliases_gz),
        "sha256": hashlib.sha256(aliases_payload).hexdigest(),
        "bucketCount": len(buckets),
        "entryCount": len(raw),
        "aliasCount": len(aliases),
        "senseCount": total_senses,
        "buckets": bucket_meta,
    }
    (out_dir / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    licenses = f"""Dictionary data pack: {pack_id}
Source: {SOURCE_NAME} {args.edition} ({SOURCE_URL})
Repository: {SOURCE_REPO}
Author: The Open English WordNet Team
License: {LICENSE_NAME} (https://creativecommons.org/licenses/by/4.0/)
Derived from Princeton WordNet (WordNet License, https://wordnet.princeton.edu/license-and-commercial-use).

Attribution: Open English WordNet {args.edition}, The Open English WordNet Team
(https://en-word.net/), licensed under CC BY 4.0; derived from Princeton WordNet.
The data was transformed into a compact offline lookup format for Locus.
"""
    (out_dir / "LICENSES.txt").write_text(licenses, encoding="utf-8")

    print(
        json.dumps(
            {
                "pack": pack_id,
                "bytes": manifest["bytes"],
                "compressedBytes": manifest["compressedBytes"],
                "bucketCount": len(buckets),
                "entryCount": len(raw),
                "aliasCount": len(aliases),
                "senseCount": total_senses,
            },
            indent=2,
        )
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
