#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Guide skill-name annotation helper.

Source of truth: tools/skill_name_zh.json, generated from LPC
`data/e2c_dict.o` by gen_skill_name_zh.py.  IDs are never rewritten; this
module only changes a bare skill id into ``id (中文)`` inside skill sections.
"""

import json
import re
from pathlib import Path

JSON_PATH = Path(__file__).with_name("skill_name_zh.json")

HEADING_RE = re.compile(r"^(#{2,6})\s+(.*)$")
ROW_RE = re.compile(r"^(\|\s*)([^|]*?)(\s*\|)(.*)$")
BULLET_RE = re.compile(r"^(-\s+)([A-Za-z][A-Za-z0-9_.+\-]*)(\s*)$")
BACKTICK_BULLET_RE = re.compile(r"^(-\s+`)([A-Za-z][A-Za-z0-9_.+\-]*)(`.*)$")
SKILL_RE = re.compile(r"^[A-Za-z][A-Za-z0-9_.+\-]*$")

SECTION_KEYWORDS = ("武功", "技能", "no_teach", "teach_skills", "set_skill")

# Field-name columns that happen to sit inside a skill section must not be
# treated as skill ids.
FIELD_NAMES = {
    "perform_id", "skill", "min_levels", "min_gongxian", "min_shen",
    "max_shen", "min_max_neili", "cost_gongxian", "gate_order",
    "level_order", "NPC", "绝招", "武功", "等级", "上限",
    # §9.6 uses these as section labels inside a skill section, not skill ids.
    "accept_ask", "inquiry", "no_teach",
}


def load_names(path=None):
    """Return the normalized id -> 中文名 mapping."""
    p = Path(path) if path else JSON_PATH
    data = json.loads(p.read_text(encoding="utf-8"))
    return data["names"]


def skill_zh(skill, names=None):
    """Render a skill id as ``id (中文)`` when a verified name exists."""
    names = names if names is not None else load_names()
    key = skill.replace("_", "-")
    zh = names.get(key)
    return f"{skill} ({zh})" if zh else skill


def _is_skill_id(cell):
    return bool(SKILL_RE.match(cell)) and cell not in FIELD_NAMES


def annotate_markdown(text, names=None, stats=None):
    """Annotate bare skill ids in skill sections; return the rewritten text."""
    names = names if names is not None else load_names()
    stats = stats if stats is not None else {}
    stats.setdefault("table_rows", 0)
    stats.setdefault("bullets", 0)
    stats.setdefault("unresolved", [])

    out = []
    active_level = None

    for line in text.splitlines(keepends=True):
        body = line.rstrip("\r\n")
        ending = line[len(body):]

        m = HEADING_RE.match(body)
        if m:
            level = len(m.group(1))
            if active_level is not None and level <= active_level:
                active_level = None
            if any(k in m.group(2) for k in SECTION_KEYWORDS):
                active_level = level
            out.append(line)
            continue

        if active_level is None:
            out.append(line)
            continue

        m = ROW_RE.match(body)
        if m and _is_skill_id(m.group(2)):
            skill = m.group(2)
            labelled = skill_zh(skill, names)
            if labelled == skill:
                stats["unresolved"].append(skill)
            else:
                stats["table_rows"] += 1
            out.append(f"{m.group(1)}{labelled}{m.group(3)}{m.group(4)}{ending}")
            continue

        m = BULLET_RE.match(body)
        if m and _is_skill_id(m.group(2)):
            skill = m.group(2)
            labelled = skill_zh(skill, names)
            if labelled == skill:
                stats["unresolved"].append(skill)
            else:
                stats["bullets"] += 1
            out.append(f"{m.group(1)}{labelled}{m.group(3)}{ending}")
            continue

        m = BACKTICK_BULLET_RE.match(body)
        if m and _is_skill_id(m.group(2)):
            skill = m.group(2)
            labelled = skill_zh(skill, names)
            if labelled == skill:
                stats["unresolved"].append(skill)
            else:
                stats["bullets"] += 1
            out.append(f"{m.group(1)}{labelled}{m.group(3)}{ending}")
            continue

        out.append(line)

    return "".join(out)


def pure_english_rows(text, names=None):
    """List (line_no, id, line) for bare skill ids still present in skill sections."""
    names = names if names is not None else load_names()
    found = []
    active_level = None

    for no, line in enumerate(text.splitlines(), 1):
        body = line.rstrip()

        m = HEADING_RE.match(body)
        if m:
            level = len(m.group(1))
            if active_level is not None and level <= active_level:
                active_level = None
            if any(k in m.group(2) for k in SECTION_KEYWORDS):
                active_level = level
            continue

        if active_level is None:
            continue

        m = ROW_RE.match(body)
        if m and _is_skill_id(m.group(2)):
            found.append((no, m.group(2), body))
            continue

        m = BULLET_RE.match(body)
        if m and _is_skill_id(m.group(2)):
            found.append((no, m.group(2), body))
            continue

        m = BACKTICK_BULLET_RE.match(body)
        if m and _is_skill_id(m.group(2)):
            found.append((no, m.group(2), body))

    return found
