#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1602: render 桃花岛 1 undocumented F_MASTER NPC into doc-ready markdown (### 2.144).

`taohua/rong.c` (黄蓉) has UCL `apprentice { deny_all = true; deny_msg = "现在国难当头，我哪里有时间收徒啊。" }`
and LPC `attempt_apprentice` that directly `return`s (refuses all disciples). She is documented as a
non-accepting master: recruitment gate is `deny_all` (unconditional refusal) with deny_msg; teach_skills and
自身武功 are documented for reference but no recruit door exists.

Tables for `set_skill` (自身武功) are emitted directly from tools/master_skills_raw.json.
`teach_skills` is sourced from `data/world/clone_lib.ucl` `teach` 块 (verified against UCL reads):
- taohua_rong (line 1343924): 27 teach_skills, family="桃花岛", all gongxian=0; no no_teach block; no inquiries block.

LPC `attempt_apprentice` 直接 `return`（LPC `permit_recruit` 直接 return 0，无自定义收徒逻辑）。
UCL `apprentice` 块：`deny_all = true`，无条件拒绝所有玩家拜师。
绝招：JSON `teach_pfm` 为 []；`inquiry_topics` 为 []；UCL 无 `inquiries` 块。
"""
import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
taohua = {e["file"]: e for e in RAW if e["family"] == "桃花岛" and e["file"].startswith("taohua/")}
assert len(taohua) == 1, len(taohua)

FILE_ORDER = [
    "taohua/rong.c",
]
for f in FILE_ORDER:
    assert f in taohua, f

OUT = Path("tools/taohua_entries_generated.md")

# ---------------------------------------------------------------------------
# UCL `teach.teach_skills` (verified against UCL reads). gongxian=0 for all.
# Keyed by UCL character ID. Each: (武功, 可教上限, 消费贡献度)
# ---------------------------------------------------------------------------
TEACH_SKILLS = {
    "taohua_rong": [
        ("force", 240, 0), ("bibo_shengong", 240, 0), ("luoying_xinfa", 220, 0), ("hand", 240, 0),
        ("strike", 240, 0), ("pikong_zhang", 220, 0), ("luoying_shenzhang", 240, 0), ("dodge", 240, 0),
        ("anying_fuxiang", 240, 0), ("parry", 220, 0), ("sword", 220, 0), ("luoying_shenjian", 220, 0),
        ("yuxiao_jian", 220, 0), ("lanhua_shou", 240, 0), ("staff", 240, 0), ("dagou_bang", 240, 0),
        ("unarmed", 200, 0), ("xiaoyaoyou", 200, 0), ("throwing", 200, 0), ("mantianhuayu_zhen", 200, 0),
        ("qimen_wuxing", 280, 0), ("count", 280, 0), ("jingluo_xue", 260, 0), ("literate", 280, 0),
        ("mathematics", 280, 0), ("cooking", 280, 0), ("martial_cognize", 220, 0),
    ],
}

# UCL character IDs
UCL_ID = {
    "taohua/rong.c": "taohua_rong",
}

SECTION_TITLES = {
    "taohua/rong.c": ("2.144", "黄蓉 (Huang Rong)"),
}

# ---------------------------------------------------------------------------
# Hand-written recruitment narrative blocks (LPC + UCL authoritative)
# LPC `attempt_apprentice` 直接 `return`（LPC `permit_recruit` 直接 return 0，拒收所有弟子）。
# UCL `apprentice` 块：`deny_all = true`，`deny_msg = "现在国难当头，我哪里有时间收徒啊。"`。
# gen 2，scholar，女性，桃花岛岛主之女，绰号「丐帮前任帮主」。
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    'taohua/rong.c': (
        [
            '- LPC `taohua/rong.c` `attempt_apprentice` 直接 `return`（LPC `permit_recruit` 直接 return 0「现在国难当头，我哪里有时间收徒啊。」，无自定义收徒逻辑，无 min_exp/min_skills/shen 门控）。',
            '  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "现在国难当头，我哪里有时间收徒啊。"` —— 无条件回绝所有玩家拜师。',
            '  门神：`deny_all` 无条件拒绝，黄蓉不收任何徒弟。',
        ],
        '> 黄蓉为桃花岛岛主黄药师独生女（gen 2，scholar，女性，绰号「丐帮前任帮主」）。**不收徒**（`deny_all=true`，`deny_msg="现在国难当头，我哪里有时间收徒啊。"`）。UCL 有 `teach` 块（27 项武功，gongxian=0，family="桃花岛"）；无 `no_teach`，无 `ask_*` 函数，无 `inquiry` 绝招授予。自身武功 27 项（见下表）。',
    ),
}

# ---------------------------------------------------------------------------
# Per-NPC inquiry topic descriptions (from UCL `inquiries` + JSON `teach_pfm`).
# Keyed by LPC file. teach_pfm 为 []，inquiry_topics 为 []，UCL 无 inquiries 块。
# ---------------------------------------------------------------------------
INQUIRY_ENTRIES = {
    "taohua/rong.c": [],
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


def teach_table(ucl_id):
    skills = TEACH_SKILLS.get(ucl_id)
    if not skills:
        return ["- 无 `teach` 块，不授武功。", ""]
    rows = ["| 武功 | 可教上限 | 消费贡献度 |", "|------|----------|----------|"]
    for sk, mx, gx in skills:
        rows.append(f"| {sk} | {mx} | {gx} |")
    return rows + [""]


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
    e = taohua[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]
    short_name = display_name.split(' (')[0]

    lines.append(f"### {sec_num} 桃花岛 (Taohua Island) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{short_name}")
    lines.append("**位置**：桃花岛（room ID 待 clone_lib.ucl 与 room 文件核对）")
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
    lines.extend(teach_table(ucl_id))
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
