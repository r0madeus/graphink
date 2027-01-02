#!/usr/bin/env python3
"""Repository hygiene checks for Locus CI and release automation.

Checks:
1. Version consistency across pubspec.yaml, rust/Cargo.toml, metainfo.xml,
   CHANGELOG.md, flatpak-flutter.yml, and bug_report.yml.
2. Offline Flatpak cargo.json covers every crates.io package in rust/Cargo.lock.
3. Relative Markdown links in README.md and docs/*.md resolve to real paths.

Also supports `--extract-changelog <version>` to print a release's CHANGELOG
section for GitHub Releases.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
import tomllib
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parent.parent


def extract_changelog_section(version: str) -> str | None:
    text = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8")
    clean = version.lstrip("v")
    pattern = re.compile(
        rf"^## {re.escape(clean)}(?:\+\d+)?[^\n]*\n(.*?)(?=^## |\Z)",
        flags=re.M | re.S,
    )
    match = pattern.search(text)
    if not match:
        return None
    return match.group(1).strip()


def check_versions(errors: list[str]) -> None:
    pubspec_text = (ROOT / "pubspec.yaml").read_text(encoding="utf-8")
    m_pub = re.search(r"^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$", pubspec_text, flags=re.M)
    if not m_pub:
        errors.append("pubspec.yaml: missing SemVer+build version")
        return
    base_ver, build_no = m_pub.group(1), m_pub.group(2)
    full_ver = f"{base_ver}+{build_no}"

    cargo_data = tomllib.loads((ROOT / "rust/Cargo.toml").read_text(encoding="utf-8"))
    cargo_ver = cargo_data.get("package", {}).get("version")
    if cargo_ver != base_ver:
        errors.append(f"rust/Cargo.toml version ({cargo_ver}) != pubspec.yaml ({base_ver})")

    meta_text = (ROOT / "linux/packaging/flatpak/io.github.r0madeus.Locus.metainfo.xml").read_text(
        encoding="utf-8"
    )
    m_meta = re.search(r'<release\s+version="(\d+\.\d+\.\d+)"', meta_text)
    if not m_meta or m_meta.group(1) != base_ver:
        found = m_meta.group(1) if m_meta else "none"
        errors.append(f"metainfo.xml top release ({found}) != pubspec.yaml ({base_ver})")

    changelog_text = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8")
    m_cl = re.search(r"^## (\d+\.\d+\.\d+)\+(\d+)", changelog_text, flags=re.M)
    if not m_cl or f"{m_cl.group(1)}+{m_cl.group(2)}" != full_ver:
        found = f"{m_cl.group(1)}+{m_cl.group(2)}" if m_cl else "none"
        errors.append(f"CHANGELOG.md top entry ({found}) != pubspec.yaml ({full_ver})")

    fp_text = (ROOT / "linux/packaging/flatpak/flatpak-flutter.yml").read_text(encoding="utf-8")
    m_fp = re.search(r"url:\s*https://github\.com/r0madeus/locus\.git\n\s*tag:\s*v(\d+\.\d+\.\d+)", fp_text)
    if not m_fp or m_fp.group(1) != base_ver:
        found = m_fp.group(1) if m_fp else "none"
        errors.append(f"flatpak-flutter.yml tag (v{found}) != pubspec.yaml (v{base_ver})")

    bug_text = (ROOT / ".github/ISSUE_TEMPLATE/bug_report.yml").read_text(encoding="utf-8")
    if full_ver not in bug_text:
        errors.append(f".github/ISSUE_TEMPLATE/bug_report.yml does not reference {full_ver}")


def check_flatpak_cargo_sources(errors: list[str]) -> None:
    lock_data = tomllib.loads((ROOT / "rust/Cargo.lock").read_text(encoding="utf-8"))
    expected: set[tuple[str, str]] = set()
    for pkg in lock_data.get("package", []):
        source = pkg.get("source", "")
        if source.startswith("registry+"):
            expected.add((pkg["name"], pkg["version"]))

    cargo_json_path = ROOT / "linux/packaging/flatpak/generated/sources/cargo.json"
    entries = json.loads(cargo_json_path.read_text(encoding="utf-8"))
    present: set[tuple[str, str]] = set()
    url_re = re.compile(r"/crates/(?P<name>[^/]+)/(?P=name)-(?P<ver>[^/]+)\.crate$")
    for entry in entries:
        url = unquote(entry.get("url", ""))
        m = url_re.search(url)
        if m:
            present.add((m.group("name"), m.group("ver")))

    missing = sorted(expected - present)
    if missing:
        sample = ", ".join(f"{n}-{v}" for n, v in missing[:8])
        more = f" (+{len(missing) - 8} more)" if len(missing) > 8 else ""
        errors.append(
            f"linux/packaging/flatpak/generated/sources/cargo.json is missing {len(missing)} "
            f"crate(s) from rust/Cargo.lock: {sample}{more}"
        )


def check_flatpak_pubspec_sources(errors: list[str]) -> None:
    lock_text = (ROOT / "pubspec.lock").read_text(encoding="utf-8")
    expected: set[tuple[str, str]] = set()
    current_name: str | None = None
    in_hosted = False
    for line in lock_text.splitlines():
        m_pkg = re.match(r"^  ([a-zA-Z0-9_]+):\s*$", line)
        if m_pkg:
            current_name = m_pkg.group(1)
            in_hosted = False
            continue
        if current_name is None:
            continue
        if re.match(r"^    source:\s+hosted\s*$", line):
            in_hosted = True
        elif in_hosted:
            m_ver = re.match(r'^    version:\s+"([^"]+)"\s*$', line)
            if m_ver:
                expected.add((current_name, m_ver.group(1)))
                current_name = None
                in_hosted = False

    pubspec_json_path = ROOT / "linux/packaging/flatpak/generated/sources/pubspec.json"
    entries = json.loads(pubspec_json_path.read_text(encoding="utf-8"))
    present: set[tuple[str, str]] = set()
    url_re = re.compile(r"/archives/(?P<name>[^/]+)-(?P<ver>[^/]+)\.tar\.gz$")
    for entry in entries:
        url = unquote(entry.get("url", ""))
        m = url_re.search(url)
        if m:
            present.add((m.group("name"), m.group("ver")))

    missing = sorted(expected - present)
    if missing:
        sample = ", ".join(f"{n}-{v}" for n, v in missing[:8])
        more = f" (+{len(missing) - 8} more)" if len(missing) > 8 else ""
        errors.append(
            f"linux/packaging/flatpak/generated/sources/pubspec.json is missing {len(missing)} "
            f"pub package(s) from pubspec.lock: {sample}{more}"
        )


def check_doc_links(errors: list[str]) -> None:
    md_files = [
        ROOT / "README.md",
        ROOT / "PRIVACY.md",
        ROOT / "AGENTS.md",
        ROOT / "ACCESSIBILITY.md",
        *sorted((ROOT / "docs").glob("*.md")),
    ]
    link_re = re.compile(r"!?\[[^\]]*\]\(([^)]+)\)")
    fence_re = re.compile(r"^\s*```")

    for md in md_files:
        if not md.exists():
            continue
        in_fence = False
        for lineno, line in enumerate(md.read_text(encoding="utf-8").splitlines(), start=1):
            if fence_re.match(line):
                in_fence = not in_fence
                continue
            if in_fence:
                continue
            for match in link_re.finditer(line):
                raw = match.group(1).strip().strip("<>")
                if not raw or raw.startswith(("#", "http://", "https://", "mailto:", "locus://")):
                    continue
                target_part = unquote(raw.split("#", 1)[0].split("?", 1)[0]).strip()
                if not target_part:
                    continue
                resolved = (md.parent / target_part).resolve()
                if not resolved.exists():
                    rel_md = md.relative_to(ROOT)
                    errors.append(f"{rel_md}:{lineno}: broken link -> {raw}")


def check_docs_index_and_terms(errors: list[str]) -> None:
    index_path = ROOT / "docs/README.md"
    if not index_path.exists():
        errors.append("docs/README.md is missing")
        return
    index_text = index_path.read_text(encoding="utf-8")
    for doc in sorted((ROOT / "docs").glob("*.md")):
        if doc.name == "README.md":
            continue
        if doc.name not in index_text:
            errors.append(f"docs/README.md does not index docs/{doc.name}")

    for md in [ROOT / "README.md", *sorted((ROOT / "docs").glob("*.md"))]:
        text = md.read_text(encoding="utf-8")
        if "UX-PARITY-PLAN.md" in text:
            errors.append(f"{md.relative_to(ROOT)}: stale reference to UX-PARITY-PLAN.md")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--extract-changelog",
        metavar="VERSION",
        help="Print the CHANGELOG.md body for VERSION and exit",
    )
    args = parser.parse_args()

    if args.extract_changelog:
        body = extract_changelog_section(args.extract_changelog)
        if not body:
            return 1
        print(body)
        return 0

    errors: list[str] = []
    check_versions(errors)
    check_flatpak_cargo_sources(errors)
    check_flatpak_pubspec_sources(errors)
    check_doc_links(errors)
    check_docs_index_and_terms(errors)

    if errors:
        print("Repo hygiene check failed:", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    print(
        "Repo hygiene OK (versions, Flatpak cargo.json/pubspec.json, and doc links verified)."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
