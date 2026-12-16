#!/usr/bin/env python3
"""Validate the installable payload before a release.

Checks, for every file under chrome/:
  * CSS @import and local url() targets exist
  * no absolute or personal paths (C:\\Users, /home/<name>, AppData, file:///)
  * no secrets, tokens or e-mail addresses
  * only expected file types are shipped
  * no stray backups, databases or profile data

Also prints SHA-256 checksums for every payload file. Use --write-manifest to
regenerate SHA256.json next to this script, and --strict to make warnings
fatal (used by CI).

Usage:
    python tools/check-package.py
    python tools/check-package.py --strict --write-manifest
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PAYLOAD = ROOT / "chrome"
MANIFEST = ROOT / "SHA256.json"
# (release zips are named by the workflow)

ALLOWED_SUFFIXES = {".css", ".svg", ".md", ".txt"}

SUSPICIOUS_PATTERNS = [
    (re.compile(r"[A-Za-z]:[\\/]{1,2}Users[\\/]", re.I), "absolute Windows user path"),
    (re.compile(r"/Users/[A-Za-z0-9._-]+/"), "absolute macOS user path"),
    (re.compile(r"/home/[A-Za-z0-9._-]+/"), "absolute Linux user path"),
    (re.compile(r"\bAppData[\\/]", re.I), "AppData path"),
    (re.compile(r"file:///", re.I), "file:// URL"),
    (re.compile(r"Mozilla[\\/]Firefox[\\/]Profiles", re.I), "Firefox profile path"),
    (re.compile(r"\b[0-9a-z]{8}\.default(?:-release)?\b"), "Firefox profile folder id"),
    (re.compile(r"https?://(?:localhost|127\.0\.0\.1|192\.168\.|10\.)"), "local URL"),
    (re.compile(r"\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{16,}\b"), "GitHub token"),
    (re.compile(r"\bsk-[A-Za-z0-9]{20,}\b"), "API key"),
    (re.compile(r"\bAKIA[0-9A-Z]{16}\b"), "AWS key"),
    (re.compile(r"\bxox[baprs]-[A-Za-z0-9-]{10,}\b"), "Slack token"),
    (re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"), "e-mail address"),
]

CSS_IMPORT = re.compile(r'@import\s+url\(\s*["\']?([^"\')]+)["\']?\s*\)', re.I)
CSS_URL = re.compile(r'url\(\s*["\']?([^"\')]+)["\']?\s*\)', re.I)
REMOTE = re.compile(r"^(?:https?|data|chrome|about|resource|moz-extension):", re.I)


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 256), b""):
            digest.update(chunk)
    return digest.hexdigest()


def iter_payload() -> list[Path]:
    if not PAYLOAD.is_dir():
        return []
    return sorted(p for p in PAYLOAD.rglob("*") if p.is_file())


def check_references(path: Path, errors: list[str]) -> None:
    if path.suffix.lower() != ".css":
        return
    text = path.read_text(encoding="utf-8", errors="replace")
    targets: list[str] = []
    for match in CSS_IMPORT.finditer(text):
        targets.append(match.group(1).strip())
    for match in CSS_URL.finditer(text):
        targets.append(match.group(1).strip())

    for target in targets:
        if not target or REMOTE.match(target) or target.startswith("#"):
            continue
        if target.startswith("/"):
            errors.append(f"{path.relative_to(ROOT)}: absolute url({target})")
            continue
        resolved = (path.parent / target).resolve()
        if not resolved.is_file():
            errors.append(f"{path.relative_to(ROOT)}: missing url({target})")


def check_contents(path: Path, warnings: list[str], errors: list[str], strict: bool) -> None:
    if path.suffix.lower() not in ALLOWED_SUFFIXES:
        message = f"{path.relative_to(ROOT)}: unexpected file type"
        (errors if strict else warnings).append(message)
        return
    if path.stat().st_size > 2 * 1024 * 1024:
        warnings.append(f"{path.relative_to(ROOT)}: larger than 2 MiB")

    if path.suffix.lower() not in {".css", ".svg", ".md", ".txt"}:
        return
    text = path.read_text(encoding="utf-8", errors="replace")
    for pattern, label in SUSPICIOUS_PATTERNS:
        for match in pattern.finditer(text):
            line = text.count("\n", 0, match.start()) + 1
            message = f"{path.relative_to(ROOT)}:{line}: {label}: {match.group(0)[:60]!r}"
            (errors if strict else warnings).append(message)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--strict", action="store_true", help="treat warnings as errors")
    parser.add_argument("--write-manifest", action="store_true", help="rewrite SHA256.json")
    parser.add_argument("--quiet", action="store_true")
    args = parser.parse_args()

    errors: list[str] = []
    warnings: list[str] = []
    files = iter_payload()

    if not files:
        print(f"error: no payload files found under {PAYLOAD}", file=sys.stderr)
        return 1

    checksums: dict[str, str] = {}
    total = 0
    for path in files:
        rel = path.relative_to(PAYLOAD).as_posix()
        checksums[rel] = sha256(path)
        total += path.stat().st_size
        check_references(path, errors)
        check_contents(path, warnings, errors, args.strict)

    for name in ("userChrome.css", "userContent.css"):
        if name not in checksums:
            errors.append(f"chrome/{name}: required entry point missing")

    if args.write_manifest and not errors:
        MANIFEST.write_text(json.dumps(checksums, indent=2, sort_keys=True) + "\n", encoding="utf-8")
        if not args.quiet:
            print(f"wrote {MANIFEST.relative_to(ROOT)}")

    if not args.quiet:
        print(f"payload: {len(checksums)} files, {total / 1024:.1f} KiB")
        for rel in sorted(checksums):
            print(f"  {checksums[rel]}  {rel}")

    for warning in warnings:
        print(f"warning: {warning}", file=sys.stderr)
    for error in errors:
        print(f"error: {error}", file=sys.stderr)

    if errors:
        print(f"\n{len(errors)} error(s), {len(warnings)} warning(s)", file=sys.stderr)
        return 1
    if args.strict and warnings:
        print(f"\n{len(warnings)} warning(s) treated as errors", file=sys.stderr)
        return 1

    if not args.quiet:
        print(f"ok: {len(warnings)} warning(s)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
