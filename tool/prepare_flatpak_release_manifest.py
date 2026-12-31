#!/usr/bin/env python3
"""Point the Flatpak manifest's app source at a specific git commit.

The committed Flatpak manifest pins the upstream source so it can be submitted
to Flathub and built offline. Release automation builds a different commit
(the release tag), so it copies the manifest and rewrites only the app's git
source to the commit being released.

Usage: prepare_flatpak_release_manifest.py <src> <commit> <dst>
"""
from __future__ import annotations

import sys
from pathlib import Path

APP_URL_MARKERS = (
    "url: https://github.com/r0madeus/locus.git",
    "url: https://github.com/r0madeus/locus",
    "url: https://github.com/r0madeus/locus/",
)


def rewrite(text: str, commit: str) -> str:
    lines = text.splitlines()
    for idx, line in enumerate(lines):
        stripped = line.strip()
        if not any(stripped.startswith(marker) for marker in APP_URL_MARKERS):
            continue

        # Walk back to the list item header ("- type: git").
        start = idx
        while start > 0 and not lines[start].lstrip().startswith("- type:"):
            start -= 1
        indent = len(lines[start]) - len(lines[start].lstrip())
        item_prefix = " " * indent

        end = idx + 1
        while end < len(lines):
            candidate = lines[end]
            if candidate.strip() and (len(candidate) - len(candidate.lstrip())) <= indent:
                break
            end += 1

        block = lines[start:end]
        new_block = []
        seen_commit = False
        for entry in block:
            entry_stripped = entry.strip()
            if entry_stripped.startswith("tag:"):
                continue
            if entry_stripped.startswith("commit:"):
                new_block.append(f"{item_prefix}  commit: {commit}")
                seen_commit = True
                continue
            new_block.append(entry)
            if entry is block[0]:
                continue
        if not seen_commit:
            # Insert commit right after the url line.
            for pos, entry in enumerate(new_block):
                if entry.strip().startswith("url:"):
                    new_block.insert(pos + 1, f"{item_prefix}  commit: {commit}")
                    break

        lines[start:end] = new_block
        return "\n".join(lines) + "\n"

    raise SystemExit("error: app git source not found in manifest")


def main() -> int:
    if len(sys.argv) != 4:
        print(__doc__, file=sys.stderr)
        return 2

    src = Path(sys.argv[1])
    commit = sys.argv[2].strip()
    dst = Path(sys.argv[3])
    if not src.is_file():
        print(f"error: manifest not found: {src}", file=sys.stderr)
        return 1
    if len(commit) < 7:
        print(f"error: invalid commit: {commit!r}", file=sys.stderr)
        return 1

    dst.write_text(rewrite(src.read_text(), commit), encoding="utf-8")
    print(f"wrote {dst} pinned to {commit}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
