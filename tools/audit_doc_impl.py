#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Audit docs/新手拜师门派指南.zh-CN.md against the Elixir implementation.

Reads tools/skills_runtime_dump.tsv produced by:

    mix run -e '...'   # see tools/dump_skills.exs

Outputs:
    tools/doc_impl_audit.json
    docs/新手拜师门派指南-实现覆盖审计.zh-CN.md

Only objectively checkable facts are reported here: skill registry entries,
perform registry entries, NPC/UCL character blocks, gate_order whitelist, and
remaining TODO(migrate) debt.  Behavioural gaps are tracked separately.
"""

from __future__ import annotations

import json
import re
from collections import defaultdict
from pathlib import Path

from skill_name_zh import (
    BACKTICK_BULLET_RE,
    BULLET_RE,
    HEADING_RE,
    ROW_RE,
    FIELD_NAMES,
    SKILL_RE,
)

ROOT = Path(__file__).resolve().parent.parent
DOC = ROOT / "docs/新手拜师门派指南.zh-CN.md"
DUMP = ROOT / "tools/skills_runtime_dump.tsv"
OUT_JSON = ROOT / "tools/doc_impl_audit.json"
OUT_MD = ROOT / "docs/新手拜师门派指南-实现覆盖审计.zh-CN.md"
LOADER = ROOT / "lib/kantele/world/loader.ex"
SKILL_DIR = ROOT / "lib/kantele/combat/skills"
UCL_DIR = ROOT / "data/world"

# LPC `kungfu/class/jueqing/chi.c:159-206` grants these can_perform keys, but
# `kungfu/skill/tie-zhang/` and `kungfu/skill/tiexian-quan/` contain no matching
# action files.  ex stores the mark via Stats.learn_perform/2 and intentionally
# exposes no runnable performer, matching the dead-grant source state.
DEAD_PERFORM_GRANTS = {
    "tiexian-quan/jia": "LPC chi.c:159-168 授 can_perform 键；无 tiexian-quan/jia.c 动作文件",
    "tie-zhang/ying": "LPC chi.c:192-206 授 can_perform 键；无 tie-zhang/ying.c 动作文件",
}

SECTION_RE = re.compile(r"^### (2\.\d+)\s+(.*)$")
CHAR_ID_RE = re.compile(r'characters\s+"([^"]+)"')
DATA_FILE_RE = re.compile(r"`(data/world/[^`]+\.ucl)`")
PERFORM_RE = re.compile(r"\b([a-z][a-z0-9_-]*)/([a-z][a-z0-9_-]*)\b")
KEY_VALUE_RE = re.compile(r"\b([a-z][a-z0-9_-]*)\s*=\s*-?[0-9]+")
MORE_RE = re.compile(r"更多[：:]\s*(.+)")

EXTRA_FIELD_NAMES = {
    "apprentice-available", "assign-apprentice", "betrayer", "class",
    "family", "force", "gate-order", "level-order", "max-qi", "min-force",
    "min-gongxian", "min-int", "min-max-neili", "min-shen", "min-skill",
    "mode", "npc-family", "per", "rank", "recruit-skill-order", "refresh",
    "required-mark", "shen-type", "skill-name", "source", "status",
    # Stat/attribute gates are not skills; they appear in min_levels columns.
    "dex", "int", "str", "con", "max-neili", "max-qi", "max-jing",
    "combat-exp", "exp", "level", "potential", "score", "shen",
    # give_item table item id that resembles a skill id.
    "dujing-2",
}


def is_skill_id(token: str) -> bool:
    return bool(SKILL_RE.match(token)) and norm(token) not in EXCLUDED_IDS


def norm(token: str) -> str:
    return token.replace("_", "-")


EXCLUDED_IDS = {norm(x) for x in FIELD_NAMES | EXTRA_FIELD_NAMES}


def split_cells(line: str) -> list[str]:
    return [c.strip() for c in line.strip().strip("|").split("|")]


def load_runtime() -> tuple[set[str], dict[tuple[str, str], str]]:
    skills: set[str] = set()
    performs: dict[tuple[str, str], str] = {}
    for line in DUMP.read_text(encoding="utf-8").splitlines():
        parts = line.split("\t")
        if len(parts) < 3:
            continue
        skill_id, module, moves = parts[0], parts[1], parts[2]
        skills.add(skill_id)
        for move in filter(None, moves.split(",")):
            performs[(skill_id, move)] = module
    return skills, performs


def extract_doc() -> dict:
    lines = DOC.read_text(encoding="utf-8").splitlines()
    section = None
    section_title = ""
    skill_refs: dict[str, set[int]] = defaultdict(set)
    perform_refs: dict[tuple[str, str], set[int]] = defaultdict(set)
    npc_refs: dict[str, dict] = {}
    can_perform_fragments: set[str] = set()
    active_level = None

    # Markdown table block state.
    table_header: list[str] | None = None

    for no, raw in enumerate(lines, 1):
        line = raw.rstrip()

        m = SECTION_RE.match(line)
        if m:
            section, section_title = m.group(1), m.group(2)
            npc_refs.setdefault(section, {
                "title": section_title,
                "line": no,
                "master": "",
                "files": set(),
                "char_ids": set(),
                "no_ucl_block": False,
            })
            table_header = None

        h = HEADING_RE.match(line)
        if h:
            level = len(h.group(1))
            if active_level is not None and level <= active_level:
                active_level = None
            if any(k in h.group(2) for k in ("武功", "技能", "no_teach", "teach_skills", "set_skill")):
                active_level = level
            table_header = None

        if section and line.startswith("**师父**"):
            master = line.split("**师父**", 1)[1].strip().lstrip("：:").split(" (")[0].strip()
            npc_refs[section]["master"] = master

        if section and "无独立 UCL" in line:
            npc_refs[section]["no_ucl_block"] = True

        if section and line.startswith("**数据文件**"):
            npc_refs[section]["files"].update(DATA_FILE_RE.findall(line))
            npc_refs[section]["char_ids"].update(CHAR_ID_RE.findall(line))

        if line.startswith("|"):
            cells = split_cells(line)
            if table_header is None:
                table_header = cells
                continue
            if all(re.fullmatch(r"[-: ]+", c or "-") for c in cells):
                continue
            if "perform_id" in table_header and len(cells) >= len(table_header):
                idx = table_header.index("perform_id")
                value = cells[idx].strip("` ")
                value = re.sub(r"\s*\(counter_perform\).*$", "", value).strip()
                if "/" in value:
                    a, b = value.split("/", 1)
                    if norm(a.strip()) != "can-perform":
                        perform_refs[(norm(a.strip()), norm(b.strip()))].add(no)
                    else:
                        can_perform_fragments.update(norm(x) for x in b.split("/") if x.strip())
                if "skill" in table_header:
                    sidx = table_header.index("skill")
                    if sidx < len(cells) and is_skill_id(cells[sidx].strip("` ")):
                        skill_refs[norm(cells[sidx].strip("` "))].add(no)
                for col in ("min_levels", "min_skills", "等级/属性/内力门"):
                    if col in table_header:
                        cidx = table_header.index(col)
                        if cidx < len(cells):
                            for k in KEY_VALUE_RE.findall(cells[cidx]):
                                if is_skill_id(k):
                                    skill_refs[norm(k)].add(no)
            if "字段" in table_header and "值" in table_header and len(cells) >= len(table_header):
                vidx = table_header.index("值")
                fidx = table_header.index("字段")
                field = cells[fidx].strip("` ")
                value = cells[vidx].strip("` ")
                if field == "perform_id" and "/" in value:
                    a, b = value.split("/", 1)
                    perform_refs[(norm(a.strip()), norm(b.strip()))].add(no)
                if field in ("min_skills", "min_levels", "skill"):
                    if field == "skill" and is_skill_id(value):
                        skill_refs[norm(value)].add(no)
                    else:
                        for k in KEY_VALUE_RE.findall(value):
                            if is_skill_id(k):
                                skill_refs[norm(k)].add(no)
            if "武功" in table_header and len(cells) >= len(table_header):
                cell = cells[0].strip("` ")
                cell = re.sub(r"\s*\([^)]*[\u4e00-\u9fff][^)]*\)$", "", cell).strip()
                if cell != "..." and is_skill_id(cell):
                    skill_refs[norm(cell)].add(no)
            continue

        table_header = None

        if active_level is None:
            continue

        m = ROW_RE.match(line)
        if m and is_skill_id(m.group(2)):
            skill_refs[norm(m.group(2))].add(no)
            continue
        m = BULLET_RE.match(line)
        if m and is_skill_id(m.group(2)):
            skill_refs[norm(m.group(2))].add(no)
            continue
        m = BACKTICK_BULLET_RE.match(line)
        if m and is_skill_id(m.group(2)):
            skill_refs[norm(m.group(2))].add(no)
            continue
        m = MORE_RE.search(line)
        if m:
            for token in re.split(r"[,\s、]+", m.group(1)):
                token = token.strip("` ).）")
                if is_skill_id(token):
                    skill_refs[norm(token)].add(no)

    skill_refs = {k: v for k, v in skill_refs.items() if k not in can_perform_fragments}

    return {
        "skills": {k: sorted(v) for k, v in sorted(skill_refs.items())},
        "performs": {f"{a}/{b}": sorted(v) for (a, b), v in sorted(perform_refs.items())},
        "npcs": {
            k: {
                "title": v["title"],
                "line": v["line"],
                "master": v["master"],
                "files": sorted(v["files"]),
                "char_ids": sorted(v["char_ids"]),
                "no_ucl_block": v["no_ucl_block"],
            }
            for k, v in sorted(npc_refs.items())
        },
    }


def skill_source_path(skill_id: str) -> Path:
    return SKILL_DIR / f"{skill_id.replace('-', '_')}.ex"


def todo_kind(path: Path) -> str | None:
    if not path.exists():
        return None
    text = path.read_text(encoding="utf-8", errors="replace")
    if "TODO(migrate)" not in text:
        return None
    m = re.search(r"TODO\(migrate\)[^\n]*", text)
    return m.group(0)[:200] if m else "TODO(migrate)"


def load_gate_whitelist() -> set[str]:
    text = LOADER.read_text(encoding="utf-8")
    m = re.search(r"@gate_order_whitelist\s*\((.*?)\)\s*\n", text, re.S)
    if not m:
        m = re.search(r"gate_order.*?whitelist.*?~\w\(\s*(.*?)\)\s*\n", text, re.S | re.I)
    if not m:
        return set()
    return set(re.findall(r'"([^"]+)"', m.group(1)))


def extract_doc_gate_orders() -> dict[str, set[int]]:
    found: dict[str, set[int]] = defaultdict(set)
    for no, line in enumerate(DOC.read_text(encoding="utf-8").splitlines(), 1):
        for value in re.findall(r"\b(lpc_[a-z0-9_]+|permit_first)\b", line):
            found[value].add(no)
    return dict(found)


def check_npcs(npcs: dict) -> list[dict]:
    ucl_cache: dict[str, str] = {}
    paths = sorted(UCL_DIR.glob("*.ucl"))
    for path in paths:
        ucl_cache[str(path.relative_to(ROOT)).replace("\\", "/")] = path.read_text(
            encoding="utf-8", errors="replace"
        )
    all_text = "\n".join(ucl_cache.values())
    gaps = []
    for sec, info in npcs.items():
        files = info["files"] or sorted(ucl_cache)
        texts = [ucl_cache.get(f, "") for f in files]
        for char_id in info["char_ids"]:
            for one_id in [x.strip() for x in char_id.split("/") if x.strip()]:
                found_in_declared = any(
                    f'characters "{one_id}"' in t or f"characters.{one_id}" in t for t in texts
                )
                if found_in_declared:
                    continue
                actual = [
                    path for path, text in ucl_cache.items()
                    if f'characters "{one_id}"' in text or f"characters.{one_id}" in text
                ]
                gaps.append({
                    "section": sec,
                    "master": info["master"],
                    "char_id": one_id,
                    "issue": "character id not found in declared data file(s)",
                    "files": files,
                    "found_in": actual,
                })
        if info["master"] and not info.get("no_ucl_block"):
            master = info["master"]
            if not any(master in t for t in texts) and master not in all_text:
                gaps.append({
                    "section": sec,
                    "master": master,
                    "issue": "master display name not found in declared data file(s)",
                    "files": files,
                })
    return gaps


def main() -> None:
    doc = extract_doc()
    runtime_skills, runtime_performs = load_runtime()

    doc_skill_ids = set(doc["skills"])
    missing_skills = {
        skill: {"lines": lines, "module_file": str(skill_source_path(skill).relative_to(ROOT)).replace("\\", "/")}
        for skill, lines in sorted(doc["skills"].items())
        if skill not in runtime_skills
    }
    missing_performs = {
        pid: {"lines": lines, "owner_module": str(runtime_performs.get(tuple(pid.split("/")), ""))}
        for pid, lines in sorted(doc["performs"].items())
        if tuple(pid.split("/")) not in runtime_performs and pid not in DEAD_PERFORM_GRANTS
    }
    dead_perform_grants = {
        pid: {"lines": doc["performs"].get(pid, []), "reason": reason}
        for pid, reason in DEAD_PERFORM_GRANTS.items()
        if pid in doc["performs"]
    }

    todo_skills = {}
    for skill in doc_skill_ids:
        note = todo_kind(skill_source_path(skill))
        if note:
            todo_skills[skill] = note

    todo_performs = {}
    for pid in doc["performs"]:
        skill_id, move = pid.split("/", 1)
        path = SKILL_DIR / "performs" / skill_id.replace("-", "_") / f"{move.replace('-', '_')}.ex"
        note = todo_kind(path)
        if note:
            todo_performs[pid] = str(path.relative_to(ROOT)).replace("\\", "/")

    whitelist = load_gate_whitelist()
    doc_gates = extract_doc_gate_orders()
    gate_gaps = {
        gate: lines for gate, lines in sorted(doc_gates.items())
        if gate != "permit_first" and whitelist and gate not in whitelist
    }

    npc_gaps = check_npcs(doc["npcs"])

    all_skill_files = list(SKILL_DIR.glob("*.ex"))
    all_perform_files = list((SKILL_DIR / "performs").glob("*/*.ex"))
    todo_all_skills = [p.name for p in all_skill_files if "TODO(migrate)" in p.read_text(encoding="utf-8", errors="replace")]
    todo_all_performs = [str(p.relative_to(SKILL_DIR)).replace("\\", "/") for p in all_perform_files if "TODO(migrate)" in p.read_text(encoding="utf-8", errors="replace")]

    report = {
        "doc": str(DOC.relative_to(ROOT)).replace("\\", "/"),
        "counts": {
            "doc_sections": len(doc["npcs"]),
            "doc_skills": len(doc_skill_ids),
            "doc_performs": len(doc["performs"]),
            "runtime_skills": len(runtime_skills),
            "runtime_performs": len(runtime_performs),
            "missing_skills": len(missing_skills),
            "missing_performs": len(missing_performs),
            "dead_perform_grants": len(dead_perform_grants),
            "doc_skill_todo": len(todo_skills),
            "doc_perform_todo": len(todo_performs),
            "npc_data_gaps": len(npc_gaps),
            "gate_order_gaps": len(gate_gaps),
            "all_skill_modules": len(all_skill_files),
            "all_skill_modules_todo": len(todo_all_skills),
            "all_perform_modules": len(all_perform_files),
            "all_perform_modules_todo": len(todo_all_performs),
        },
        "missing_skills": missing_skills,
        "missing_performs": missing_performs,
        "dead_perform_grants": dead_perform_grants,
        "doc_skill_todo": todo_skills,
        "doc_perform_todo": todo_performs,
        "npc_data_gaps": npc_gaps,
        "gate_order_whitelist": sorted(whitelist),
        "doc_gate_orders": {k: sorted(v)[:20] for k, v in sorted(doc_gates.items())},
        "gate_order_gaps": gate_gaps,
        "repo_wide_todo": {
            "skills": todo_all_skills,
            "performs": todo_all_performs,
        },
        "doc_refs": doc,
    }
    OUT_JSON.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")

    c = report["counts"]
    lines = [
        "# 《新手拜师门派指南》→ ex 实现覆盖审计",
        "",
        "> 自动生成：`python tools/audit_doc_impl.py`（先生成 `tools/skills_runtime_dump.tsv`）。",
        "> 审计口径：指南中的 skill id / perform_id / NPC 数据块 / gate_order 与 ex 注册表、UCL 数据、Loader 白名单交叉核对。",
        "",
        "## 1. 总览",
        "",
        "| 指标 | 数值 |",
        "|------|------|",
        f"| 指南 §2 条目 | {c['doc_sections']} |",
        f"| 指南引用的 skill id | {c['doc_skills']} |",
        f"| 指南引用的 perform_id | {c['doc_performs']} |",
        f"| ex 运行时注册 skill | {c['runtime_skills']} |",
        f"| ex 运行时注册 perform | {c['runtime_performs']} |",
        f"| **指南有、ex 无 skill** | **{c['missing_skills']}** |",
        f"| **指南有、ex 无 perform** | **{c['missing_performs']}** |",
        f"| LPC 死授 perform 键（不实现动作，保真保留标记） | {c['dead_perform_grants']} |",
        f"| 指南 skill 仍含 TODO(migrate) | {c['doc_skill_todo']} |",
        f"| 指南 perform 仍含 TODO(migrate) | {c['doc_perform_todo']} |",
        f"| NPC/UCL 数据块缺口 | {c['npc_data_gaps']} |",
        f"| gate_order 白名单缺口 | {c['gate_order_gaps']} |",
        f"| 全库 skill 模块 TODO(migrate) | {c['all_skill_modules_todo']}/{c['all_skill_modules']} |",
        f"| 全库 perform 模块 TODO(migrate) | {c['all_perform_modules_todo']}/{c['all_perform_modules']} |",
        "",
    ]

    def table(title: str, mapping: dict, header: tuple[str, str]) -> None:
        lines.extend([f"## {title}", "", f"| {header[0]} | {header[1]} |", "|---|---|"])
        if mapping:
            for key, value in mapping.items():
                lines.append(f"| `{key}` | {value} |")
        else:
            lines.append("| （无） | — |")
        lines.append("")

    missing_skill_rows = {
        k: f"行 {', '.join(map(str, v['lines'][:20]))}；{v['module_file']}"
        for k, v in missing_skills.items()
    }
    missing_perform_rows = {
        k: f"行 {', '.join(map(str, v['lines'][:20]))}；宿主 {v['owner_module'] or '—'}"
        for k, v in missing_performs.items()
    }
    npc_gap_rows = {
        f"§{v['section']} {v.get('master','')} / `{v.get('char_id','—')}`": (
            v["issue"] + (f"；实际在 {', '.join(v['found_in'])}" if v.get("found_in") else "")
        )
        for v in npc_gaps
    }
    gate_gap_rows = {k: f"行 {', '.join(map(str, v[:20]))}" for k, v in gate_gaps.items()}
    table("2. 指南有、ex 无的 skill", missing_skill_rows, ("skill id", "指南行号 / 预期文件"))
    table("3. 指南有、ex 无的 perform", missing_perform_rows, ("perform_id", "指南行号 / 宿主模块"))
    dead_perform_rows = {
        k: f"行 {', '.join(map(str, v['lines'][:20]))}；{v['reason']}"
        for k, v in dead_perform_grants.items()
    }
    table("3a. LPC 死授 perform 键（非实现缺口）", dead_perform_rows, ("perform_id", "依据"))
    table("4. NPC / UCL 数据块缺口", npc_gap_rows, ("条目", "问题"))
    table("5. gate_order 白名单缺口", gate_gap_rows, ("gate_order", "指南行号"))

    lines.extend([
        "## 6. TODO(migrate) 迁移债",
        "",
        f"指南引用的 skill 中仍有 {c['doc_skill_todo']} 个 `TODO(migrate)`；"
        f"指南引用的 perform 中仍有 {c['doc_perform_todo']} 个。完整清单见 `tools/doc_impl_audit.json`。",
        "",
        "## 7. 审计边界",
        "",
        "- 本审计只覆盖可机械核对的结构项；收徒门、问询门、授艺文案等行为差异需逐条对照 LPC 源码。",
        "- `perform_id` 由指南表格的 `perform_id` 列抽取，路径、代码注释中的斜杠已排除。",
        "- skill id 的 `_` 归一化为 `-` 后与 ex 注册表比较。",
        "",
    ])
    OUT_MD.write_text("\n".join(lines), encoding="utf-8")
    print(json.dumps(c, ensure_ascii=False, indent=2))
    print(f"wrote {OUT_JSON.relative_to(ROOT)}")
    print(f"wrote {OUT_MD.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
