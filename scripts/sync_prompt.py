#!/usr/bin/env python3
"""Keeps the agent deployment prompt in README.md identical to docs/agent-prompt.md.

Usage: python3 scripts/sync_prompt.py          copy the prompt into README.md
       python3 scripts/sync_prompt.py --check  fail if the two differ
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BLOCK = re.compile(r"<!-- prompt:start -->\n(.*?)\n<!-- prompt:end -->", re.S)


def main() -> int:
    source = BLOCK.search((ROOT / "docs" / "agent-prompt.md").read_text())
    readme_path = ROOT / "README.md"
    readme = readme_path.read_text()
    target = BLOCK.search(readme)
    if not source or not target:
        print("prompt markers missing in docs/agent-prompt.md or README.md", file=sys.stderr)
        return 1
    if source.group(1) == target.group(1):
        print("README.md prompt matches docs/agent-prompt.md.")
        return 0
    if "--check" in sys.argv:
        print("README.md prompt differs from docs/agent-prompt.md; run scripts/sync_prompt.py", file=sys.stderr)
        return 1
    readme_path.write_text(readme[: target.start(1)] + source.group(1) + readme[target.end(1) :])
    print("README.md prompt updated.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
