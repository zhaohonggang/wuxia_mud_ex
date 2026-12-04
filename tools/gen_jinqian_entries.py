#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1604: render 金钱帮 1 undocumented F_MASTER NPC into doc-ready markdown (### 2.148).

`misc/shangguan.c` (上官银票, 金钱帮帮主, gen 1):
- LPC 中无 attempt_apprentice/recognize_apprentice，ask_me 是死声明；不收徒。
- UCL `characters "misc_shangguan"` 块：仅保属性、门派（family="金钱帮"）、随身装备，**无 `teach`、`apprentice`、`inquiries` 块**。
- set_skill 仅 1 项：idle-force (500)。no_teach: []；teach_pfm: []；inquiry_topics: []。

记为「无正式拜师流程 / 不收徒」，保留自身武功供参考，无 teach_skills、无 no_teach、无绝招授予。

Tables for `set_skill` (自身武功) are emitted directly from tools/master_skills_raw.json.
"""
import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
jinqian = {e["file"]: e for e in RAW if e["family"] == "金钱帮"}
assert len(jinqian) == 1, len(jinqian)

FILE_ORDER = [
    "misc/shangguan.c",
]
for f in FILE_ORDER:
    assert f in jinqian, f

OUT = Path("tools/jinqian_entries_generated.md")

# UCL character IDs
UCL_ID = {
    "misc/shangguan.c": "misc_shangguan",
}

SECTION_TITLES = {
    "misc/shangguan.c": ("2.148", "上官银票 (Shangguan Yinpiao)"),
}

# ---------------------------------------------------------------------------
# Hand-written recruitment narrative blocks (LPC + UCL authoritative)
# LPC 无 attempt_apprentice，UCL 无 apprentice 块 -> 无正式拜师流程，不收徒。
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    'misc/shangguan.c': (
        [
            '- LPC `misc/shangguan.c` 继承 F_MASTER 但**未定义 `attempt_apprentice`**（`attempt_apprentice: null`），ask_me 为死声明；LPC 中无数值门控（无 min_exp/min_skills/shen/gender 门）。',
            '  UCL `characters "misc_shangguan"` 块：仅包含 name/aliases/description/gender/age/shen_type/family/combat/carry，**无 `teach` 块、无 `apprentice` 块、无 `inquiries` 块**。',
            '  门神：无 `apprentice` 块，无正式收徒门控；上官银票不收任何徒弟，亦不授武功。',
        ],
        '> 上官银票为金钱帮帮主（gen 1，男性）。**不收徒**（UCL 无 `apprentice` 块，LPC 无 `attempt_apprentice`，无正式拜师流程）。UCL 无 `teach` 块，不授武功；无 `no_teach`，无 `ask_*`/`inquiry` 绝招授予。自身武功 1 项（idle-force，见下表）。',
    ),
}

# ---------------------------------------------------------------------------
# Per-NPC inquiry topic descriptions (from UCL `inquiries` + JSON `teach_pfm`).
# ---------------------------------------------------------------------------
INQUIRY_ENTRIES = {
    "misc/shangguan.c": [],
}


def skill_table(e, label):
    rows = [f"| {label} |", "|------|------|"]
    for s in e["set_skill"]:
        rows.append(f"| {s['skill']} | {s['level']} |")
    return "\n".join(rows)


def no_teach_lines(ucl_id, e):
    skills = e["no_teach"]
    if not skills:
        return ["- 无 `no_teach`。", ""]
    out = []
    for sk in skills:
        out.append(f"- `{sk}` — LPC `set(\"no_teach/{sk}\")` 确认。")
    return out + [""]


def inquiry_lines(fname):
    entries = INQUIRY_ENTRIES.get(fname, [])
    if not entries:
        return ["- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。", ""]
    out = []
    n = 0
    for topic_name, desc in entries:
        n += 1
        out.append(f"  {n}. `{topic_name}` {desc}")
    return out + [""]


lines = []

for fname in FILE_ORDER:
    e = jinqian[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]
    short_name = display_name.split(' (')[0]

    lines.append(f"### {sec_num} 金钱帮 (Jinqian Bang) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{short_name}")
    lines.append("**位置**：金钱帮（room ID 待 clone_lib.ucl 与 room 文件核对）")
    lines.append(ucl_line)
    lines.append(f'**LPC 源码**：`/c/files/git/mud/kungfu/class/{fname}`')
    lines.append("")
    lines.append("#### 加入条件 (`apprentice` 块)")
    lines.append("")
    lines.extend(gate_lines)
    lines.append("")
    lines.append(note_line)
    lines.append("")
    lines.append("#### 可学习武功 (`teach_skills`)")
    lines.append("")
    lines.append("- 无 `teach` 块，不授武功。")
    lines.append("")
    lines.append(f"#### {short_name} ({ucl_id}) 自身武功 (LPC `{fname}`)")
    lines.append("")
    lines.append(skill_table(e, "武功 | 等级"))
    lines.append("")
    lines.append("#### 不可学习 (no_teach)")
    lines.append("")
    for line in no_teach_lines(ucl_id, e):
        lines.append(line)
    lines.append("")
    lines.append("#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`")
    lines.append("")
    for line in inquiry_lines(fname):
        lines.append(line)
    lines.append("---")
    lines.append("")

OUT.write_text(annotate_markdown("\n".join(lines)), encoding="utf-8")
print(f"Wrote {OUT} ({len(lines)} lines)")
