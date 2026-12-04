#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1605: render 黄河帮 1 undocumented F_MASTER NPC into doc-ready markdown (### 2.149).

`riyue/huang.c` (黄伯流, 黄河帮帮主, gen 7, scholar, 男性):
- LPC `attempt_apprentice` 直接 `command("say 我不收徒。")`，拒收所有弟子，permit_recruit_first=false, permit_recruit_called=false。
- UCL: 无独立 `characters` 块（`riyue/huang.c` 在 clone_lib.ucl 中无对应 characters 段），无 teach/apprentice/inquiries 块。
- set_skill 14 项（全部 180 级，literate 140）。no_teach: []；teach_pfm: []；inquiry_topics: []。

记为「不收徒」，保留自身武功 14 项供参考，无 teach_skills、无 no_teach、无绝招授予。

Tables for `set_skill` (自身武功) are emitted directly from tools/master_skills_raw.json.
"""
import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
huanghe = {e["file"]: e for e in RAW if e.get("family") == "黄河帮"}
assert len(huanghe) == 1, len(huanghe)

FILE_ORDER = [
    "riyue/huang.c",
]
for f in FILE_ORDER:
    assert f in huanghe, f

OUT = Path("tools/huanghe_entries_generated.md")

# UCL character IDs (无独立块)
UCL_ID = {
    "riyue/huang.c": None,
}

SECTION_TITLES = {
    "riyue/huang.c": ("2.149", "黄伯流 (Huang Boliu)"),
}

# ---------------------------------------------------------------------------
# Hand-written recruitment narrative blocks (LPC + UCL authoritative)
# LPC `attempt_apprentice` 直接 say 拒绝，不收徒。UCL 无 apprentice 块。
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    'riyue/huang.c': (
        [
            '- LPC `riyue/huang.c` `attempt_apprentice` 直接 `command("say 我不收徒。")`，拒收所有弟子，无 permit_recruit 调用，无 min_exp/min_skills/shen/gender 门控。',
            '  UCL: 无独立 `characters` 块（`data/world/clone_lib.ucl` 中 `riyue/huang.c` 无对应 characters 段），无 `teach`、`apprentice`、`inquiries` 块。',
            '  门神：无 `apprentice` 块，无正式收徒门控；黄伯流不收任何徒弟，亦不授武功。',
        ],
        '> 黄伯流为黄河帮帮主（gen 7，scholar，男性，绰号「银髯蛟」）。**不收徒**（LPC `attempt_apprentice` 直接 say 拒绝，UCL 无 `apprentice` 块，无正式拜师流程）。UCL 无 `teach` 块，不授武功；无 `no_teach`，无 `ask_*`/`inquiry` 绝招授予。自身武功 14 项（见下表）。',
    ),
}

# ---------------------------------------------------------------------------
# Per-NPC inquiry topic descriptions (from UCL `inquiries` + JSON `teach_pfm`).
# ---------------------------------------------------------------------------
INQUIRY_ENTRIES = {
    "riyue/huang.c": [],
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
    e = huanghe[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]
    short_name = display_name.split(' (')[0]

    lines.append(f"### {sec_num} 黄河帮 (Huanghe Bang) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{short_name}")
    lines.append("**位置**：黄河帮（room ID 待 clone_lib.ucl 与 room 文件核对）")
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
    lines.append(f"#### {short_name} ({ucl_id if ucl_id else '无独立 UCL ID'}) 自身武功 (LPC `{fname}`)")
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
