#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Apply skill_name_zh.json annotations to the guide and generated entry files."""

import argparse
from pathlib import Path

from skill_name_zh import annotate_markdown, load_names

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_TARGETS = [ROOT / "docs/新手拜师门派指南.zh-CN.md"] + sorted(
    (ROOT / "tools").glob("*_entries_generated.md")
)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("files", nargs="*", help="optional explicit target files")
    args = ap.parse_args()

    targets = [Path(f).resolve() for f in args.files] if args.files else DEFAULT_TARGETS
    names = load_names()

    for path in targets:
        before = path.read_text(encoding="utf-8")
        stats = {}
        after = annotate_markdown(before, names, stats)
        if after != before:
            path.write_text(after, encoding="utf-8")
        unresolved = sorted(set(stats.get("unresolved", [])))
        print(
            f"{path.relative_to(ROOT)}: "
            f"rows={stats.get('table_rows', 0)} bullets={stats.get('bullets', 0)} "
            f"unresolved={len(unresolved)}"
            + (f" [{', '.join(unresolved)}]" if unresolved else "")
        )


if __name__ == "__main__":
    main()
