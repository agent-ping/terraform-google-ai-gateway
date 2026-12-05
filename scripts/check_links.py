#!/usr/bin/env python3
"""Checks that relative links and file references in the Markdown docs exist.

External URLs are not fetched. Usage: python3 scripts/check_links.py
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LINK = re.compile(r"\[[^\]]*\]\(([^)\s]+)\)")
# Backticked repository paths such as `docs/security.md` or `tests/STATUS.md`.
PATH_REF = re.compile(r"`((?:docs|tests|examples|scripts|schemas|modules|config|\.github)/[A-Za-z0-9_./-]+|[A-Z]+\.md|deployment-manifest\.json)`")


def main() -> int:
    missing = []
    for doc in sorted(ROOT.rglob("*.md")):
        if ".terraform" in doc.parts:
            continue
        text = doc.read_text()
        targets = set()
        for target in LINK.findall(text):
            if re.match(r"^(https?:|mailto:|#)", target):
                continue
            targets.add((doc.parent / target.split("#")[0]).resolve())
        for target in PATH_REF.findall(text):
            if "<" in target or "*" in target:
                continue
            targets.add((ROOT / target).resolve())
        for target in sorted(targets):
            if not target.exists():
                missing.append(f"{doc.relative_to(ROOT)}: {target.relative_to(ROOT)} does not exist")
    if missing:
        print("Broken references:", file=sys.stderr)
        for line in missing:
            print(f"  - {line}", file=sys.stderr)
        return 1
    print("All relative links and file references resolve.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
