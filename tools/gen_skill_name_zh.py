#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Generate tools/skill_name_zh.json from authoritative LPC sources.

Priority: manual overrides > existing guide annotations > LPC data/e2c_dict.o.

The guide already established names for common skills (e.g. force => 内功),
while the LPC dictionary uses the more formal 基本内功.  Keeping the guide's
established labels avoids churn and internal inconsistency; the dictionary
fills every id the guide has not yet annotated.  Keys are normalized with
``_`` -> ``-``; original id spelling is preserved in the guide by
skill_name_zh.py.
"""

import json
import re
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
E2C = Path("C:/files/git/mud/data/e2c_dict.o")
GUIDE = ROOT / "docs/新手拜师门派指南.zh-CN.md"
OUT = ROOT / "tools/skill_name_zh.json"

MANUAL_OVERRIDES = {
    # LPC only has commented-out set_skill("tiezhu-juedao", ...) in
    # shaolin/xuan-ku.c, cheng-xing.c, cheng-xin2.c; no e2c_dict entry exists.
    # Literal translation from the id, recorded explicitly for auditability.
    "tiezhu-juedao": "铁帚绝刀",
}

DICT_RE = re.compile(r'"([^"]+)"\s*:\s*"((?:[^"\\]|\\.)*)"')
ANNOTATION_RE = re.compile(
    r"^([A-Za-z][A-Za-z0-9_.+\-]*)\s*[（(]\s*([^）)]+?)\s*[）)]"
)


def norm(key):
    return key.replace("_", "-")


def guide_annotations():
    found = {}
    for line in GUIDE.read_text(encoding="utf-8").splitlines():
        cell = line.strip().lstrip("|").split("|")[0].strip()
        cell = cell.lstrip("-`").strip()
        m = ANNOTATION_RE.match(cell)
        if m and re.search(r"[\u4e00-\u9fff]", m.group(2)):
            found.setdefault(norm(m.group(1)), m.group(2).strip())
    return found


def main():
    raw = E2C.read_text(encoding="utf-8")
    dictionary = {norm(k): v for k, v in DICT_RE.findall(raw)}

    names = dict(dictionary)
    names.update(guide_annotations())
    names.update(MANUAL_OVERRIDES)
    names = {k: names[k] for k in sorted(names)}

    payload = {
        "_meta": {
            "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
            "primary_source": "C:/files/git/mud/data/e2c_dict.o",
            "secondary_source": "docs/新手拜师门派指南.zh-CN.md (existing id (中文) rows)",
            "normalization": "_ -> -",
            "dictionary_entries": len(dictionary),
            "guide_fallback_entries": len(guide_annotations()),
            "manual_overrides": MANUAL_OVERRIDES,
            "note": "IDs are never rewritten; only Chinese labels are added.",
        },
        "names": names,
    }
    OUT.write_text(
        json.dumps(payload, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(
        f"wrote {OUT.relative_to(ROOT)}: {len(names)} names "
        f"(dict={len(dictionary)}, manual={len(MANUAL_OVERRIDES)})"
    )


if __name__ == "__main__":
    main()
