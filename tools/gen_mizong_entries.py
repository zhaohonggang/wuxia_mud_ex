#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1607: render 密宗 1 undocumented F_MASTER NPC into doc-ready markdown (### 2.152).

`tianlongsi/jiumozhi.c` (鸠摩智, 密宗, gen 1, 掌门, class=bonze, 男性, 绰号「大轮明王」):
- LPC 中未定义 attempt_apprentice (`attempt_apprentice: null`)，无自定义收徒逻辑。
- UCL `characters "tianlongsi_jiumozhi"` 块：无 `teach` 块、无 `apprentice` 块，有 `inquiries` 块（2 项：焚身、天寰神炎，sect_master_grant，gate_order lpc_jiumozhi_fen / lpc_jiumozhi_yan）和 `accept` 块（六脉神剑谱计数授火焰刀）。
- set_skill 21 项（strike 600，huoyan-dao 260+10，其余 260，literate 260）。no_teach: []；teach_pfm: []。
- 记为「不授常规武功、不收徒」，仅开放 2 项绝招问询 + 接受六脉神剑谱授火焰刀。

Tables for `set_skill` (自身武功) are emitted directly from tools/master_skills_raw.json.
"""
import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
mizong = {e["file"]: e for e in RAW if e.get("family") == "密宗"}
assert len(mizong) == 1, len(mizong)

FILE_ORDER = [
    "tianlongsi/jiumozhi.c",
]
for f in FILE_ORDER:
    assert f in mizong, f

OUT = Path("tools/mizong_entries_generated.md")

# UCL character IDs
UCL_ID = {
    "tianlongsi/jiumozhi.c": "tianlongsi_jiumozhi",
}

SECTION_TITLES = {
    "tianlongsi/jiumozhi.c": ("2.152", "鸠摩智 (Jiumozhi)"),
}

# ---------------------------------------------------------------------------
# Hand-written recruitment narrative blocks (LPC + UCL authoritative)
# LPC 未定义 attempt_apprentice (null)，UCL 无 apprentice 块 -> 不收徒。
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    'tianlongsi/jiumozhi.c': (
        [
            '- LPC `tianlongsi/jiumozhi.c` 未定义 `attempt_apprentice` (`attempt_apprentice: null`)，无自定义收徒逻辑，无 min_exp/min_skills/shen/gender 门控。',
            '  UCL `characters "tianlongsi_jiumozhi"` 块：无 `teach` 块、无 `apprentice` 块，有 `inquiries` 块（2 项：焚身、天寰神炎，sect_master_grant）和 `accept` 块（接受六脉神剑谱，授火焰刀）。',
            '  门神：无 `apprentice` 块，无正式收徒门控；鸠摩智不收徒弟，亦不授常规武功。',
        ],
        '> 鸠摩智为密宗 gen=1 掌门（class=bonze，男性，绰号「大轮明王」，原雪山寺掌门）。**不收徒**（UCL 无 `apprentice` 块，LPC 未定义 `attempt_apprentice`，无正式拜师流程）。UCL 无 `teach` 块，不授常规武功；无 `no_teach`。绝招通过 UCL `inquiries` 块授予：焚身 (`huoyan-dao/fen`, gate_order `lpc_jiumozhi_fen`)、天寰神炎 (`huoyan-dao/yan`, gate_order `lpc_jiumozhi_yan`)。另接受「六脉神剑谱」计数授火焰刀（`accept` 块）。自身武功 21 项（见下表）。',
    ),
}

# ---------------------------------------------------------------------------
# Per-NPC inquiry topic descriptions (from UCL `inquiries` + JSON `teach_pfm`).
# ---------------------------------------------------------------------------
INQUIRY_ENTRIES = {
    "tianlongsi/jiumozhi.c": [
        ("焚身", '→ `sect_master_grant` 授予 `huoyan-dao/fen`（「焚身」），gate_order `lpc_jiumozhi_fen`，no_family_check=true，min_levels={huoyan_dao:180}，max_shen=-65000，min_gongxian=600/cost_gongxian=600，improve_skills=[strike, huoyan-dao, martial-cognize]，learned="你通晓了焚身的奥妙。"'),
        ("天寰神炎", '→ `sect_master_grant` 授予 `huoyan-dao/yan`（「天寰神炎」），gate_order `lpc_jiumozhi_yan`，no_family_check=true，min_levels={force:220, max_neili:5000, huoyan_dao:220}，level_order=[force, max_neili, huoyan_dao]，max_shen=-120000，min_gongxian=1200/cost_gongxian=1200，improve_skills=[strike, huoyan-dao, martial-cognize]，learned="你学会了「天寰神炎」。"'),
    ],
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
    e = mizong[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]
    short_name = display_name.split(' (')[0]

    lines.append(f"### {sec_num} 密宗 (Mizong Sect) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{short_name}")
    lines.append("**位置**：密宗（room ID 待 clone_lib.ucl 与 room 文件核对）")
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
    lines.append("- 无 `teach` 块，不授常规武功。")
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
