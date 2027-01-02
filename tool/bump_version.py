#!/usr/bin/env python3
"""Synchronize Locus version numbers across all release metadata files.

Usage:
    python3 tool/bump_version.py <MAJOR.MINOR.PATCH> [--build N] [--date YYYY-MM-DD] [--no-cargo-check]
"""
from __future__ import annotations

import argparse
import datetime
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SEMVER_RE = re.compile(r"^\d+\.\d+\.\d+$")


def replace_once(path: Path, pattern: str, replacement: str, *, flags: int = 0) -> None:
    text = path.read_text(encoding="utf-8")
    updated, count = re.subn(pattern, replacement, text, count=1, flags=flags)
    if count != 1:
        raise SystemExit(f"error: expected 1 match for {pattern!r} in {path}")
    path.write_text(updated, encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("version", help="Target SemVer version (e.g. 0.21.0)")
    parser.add_argument("--build", type=int, default=None, help="Explicit build number (default: current + 1)")
    parser.add_argument(
        "--date",
        default=datetime.date.today().isoformat(),
        help="Release date YYYY-MM-DD (default: today)",
    )
    parser.add_argument(
        "--no-cargo-check",
        action="store_true",
        help="Skip running `cargo check` to refresh rust/Cargo.lock",
    )
    args = parser.parse_args()

    if not SEMVER_RE.match(args.version):
        raise SystemExit(f"error: invalid SemVer version: {args.version!r}")

    pubspec = ROOT / "pubspec.yaml"
    pubspec_text = pubspec.read_text(encoding="utf-8")
    match = re.search(r"^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$", pubspec_text, flags=re.M)
    if not match:
        raise SystemExit("error: could not parse version in pubspec.yaml")
    current_build = int(match.group(2))
    next_build = args.build if args.build is not None else current_build + 1
    full_ver = f"{args.version}+{next_build}"

    replace_once(
        pubspec,
        r"^version:\s*\d+\.\d+\.\d+\+\d+\s*$",
        f"version: {full_ver}",
        flags=re.M,
    )
    replace_once(
        ROOT / "rust/Cargo.toml",
        r'^version\s*=\s*"\d+\.\d+\.\d+"\s*$',
        f'version = "{args.version}"',
        flags=re.M,
    )

    bug_tpl = ROOT / ".github/ISSUE_TEMPLATE/bug_report.yml"
    bug_text = bug_tpl.read_text(encoding="utf-8")
    bug_text = re.sub(r"\d+\.\d+\.\d+\+\d+", full_ver, bug_text)
    bug_tpl.write_text(bug_text, encoding="utf-8")

    flatpak_tpl = ROOT / "linux/packaging/flatpak/flatpak-flutter.yml"
    replace_once(
        flatpak_tpl,
        r"^(\s*tag:\s*)v\d+\.\d+\.\d+\s*$",
        rf"\1v{args.version}",
        flags=re.M,
    )

    metainfo = ROOT / "linux/packaging/flatpak/io.github.r0madeus.Locus.metainfo.xml"
    meta_text = metainfo.read_text(encoding="utf-8")
    if f'version="{args.version}"' not in meta_text:
        replace_once(
            metainfo,
            r"(<releases>\n)",
            rf'\1    <release version="{args.version}" date="{args.date}"/>\n',
        )

    changelog = ROOT / "CHANGELOG.md"
    changelog_text = changelog.read_text(encoding="utf-8")
    if f"## {args.version}+" not in changelog_text:
        replace_once(
            changelog,
            r"(^## \d+\.\d+\.\d+\+\d+)",
            f"## {full_ver} — Release Title ({args.date})\n- **Summary:** fill in English release notes before tagging.\n\n\\1",
            flags=re.M,
        )

    if not args.no_cargo_check:
        subprocess.run(
            ["cargo", "check", "--manifest-path", str(ROOT / "rust/Cargo.toml"), "--quiet"],
            check=True,
        )

    print(f"Bumped Locus to {full_ver} ({args.date}).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
