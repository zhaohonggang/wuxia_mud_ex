#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Fail if any skill section still contains a bare English skill id."""

import sys
from pathlib import Path

from skill_name_zh import pure_english_rows

ROOT = Path(__file__).resolve().parent.parent
TARGETS = [ROOT / "docs/新手拜师门派指南.zh-CN.md"] + sorted(
    (ROOT / "tools").glob("*_entries_generated.md")
)


def main():
    failed = False
    for path in TARGETS:
        rows = pure_english_rows(path.read_text(encoding="utf-8"))
        rel = path.relative_to(ROOT)
        if rows:
            failed = True
            print(f"FAIL {rel}: {len(rows)} bare skill id(s)")
            for no, skill, line in rows[:20]:
                print(f"  {no}: {skill} | {line.strip()[:120]}")
        else:
            print(f"OK   {rel}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
