#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1593: render 神龙教 5 undocumented F_MASTER NPCs into doc-ready markdown (### 2.108-2.112).

Tables for `set_skill` (自身武功) and `no_teach` are emitted directly from tools/master_skills_raw.json.
`teach_skills` for 陆高轩/瘦头陀/苏荃/殷锦 are sourced from `data/world/clone_lib.ucl` `teach` 块
(verified against UCL reads: lu 49801-49815, shou 50331-50346, su 49950-49968, yin 50180-50197);
zhangwuji... 张淡月 无 `teach` 块。所有 teach gongxian=0。
绝招：全部 5 位 JSON `inquiry_topics` 为空；仅 陆高轩 有 "秘籍"/"me"（UCL 值 "inquire about me (unimplemented)"，非武功绝招，未实现）。
Narrative blocks (attempt_apprentice) are hand-written from LPC reads：5 位均不收徒，attempt_apprentice
**不调用 permit_recruit**，直接返回拒绝（permit_recruit_first=false）。
"""

import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
shenlong = {e["file"]: e for e in RAW if e["family"] == "神龙教" and e["file"].startswith("shenlong/")}
assert len(shenlong) == 5, len(shenlong)

OUT = Path("tools/shenlong_entries_generated.md")

# ---------------------------------------------------------------------------
# UCL `teach.teach_skills` (verified against UCL reads). gongxian=0 for all.
# Keyed by UCL character ID. None = 无 teach 块（张淡月）。Each: (武功, 可教上限, 消费贡献度)
# ---------------------------------------------------------------------------
TEACH_SKILLS = {
    "shenlong_lu": [
        ("force", 120, 0), ("shenlong_xinfa", 120, 0), ("dodge", 120, 0), ("yixingbu", 120, 0),
        ("hand", 120, 0), ("shenlong_bashi", 120, 0), ("parry", 120, 0), ("staff", 120, 0),
        ("shedao_qigong", 120, 0), ("literate", 120, 0),
    ],
    "shenlong_shou": [
        ("force", 150, 0), ("hand", 150, 0), ("strike", 150, 0), ("staff", 150, 0), ("parry", 150, 0),
        ("dodge", 150, 0), ("yixingbu", 150, 0), ("shenlong_bashi", 150, 0), ("huagu_mianzhang", 150, 0),
        ("shenlong_xinfa", 150, 0), ("shedao_qigong", 150, 0),
    ],
    "shenlong_su": [
        ("force", 150, 0), ("shenlong_xinfa", 150, 0), ("dodge", 180, 0), ("yixingbu", 160, 0),
        ("hand", 150, 0), ("strike", 180, 0), ("shenlong_bashi", 150, 0), ("huagu_mianzhang", 120, 0),
        ("parry", 150, 0), ("staff", 150, 0), ("shedao_qigong", 120, 0), ("literate", 100, 0),
        ("medical", 200, 0), ("shenlong_mixin", 200, 0),
    ],
    "shenlong_yin": [
        ("force", 130, 0), ("dodge", 120, 0), ("strike", 110, 0), ("claw", 110, 0), ("parry", 120, 0),
        ("staff", 110, 0), ("literate", 50, 0), ("huagong_dafa", 130, 0), ("zhaixinggong", 120, 0),
        ("chousui_zhang", 110, 0), ("sanyin_wugongzhao", 110, 0), ("shenlong_xinfa", 100, 0),
        ("shedao_qigong", 100, 0),
    ],
    "shenlong_zhang": None,
}

# ---------------------------------------------------------------------------
# UCL character IDs
# ---------------------------------------------------------------------------
UCL_ID = {
    "shenlong/lu.c": "shenlong_lu",
    "shenlong/shou.c": "shenlong_shou",
    "shenlong/su.c": "shenlong_su",
    "shenlong/yin.c": "shenlong_yin",
    "shenlong/zhang.c": "shenlong_zhang",
}

SECTION_TITLES = {
    "shenlong/lu.c":   ("2.108", "陆高轩 (Lu Gaoxuan)"),
    "shenlong/shou.c": ("2.109", "瘦头陀 (Shou Toutuo)"),
    "shenlong/su.c":   ("2.110", "苏荃 (Su Quan)"),
    "shenlong/yin.c":  ("2.111", "殷锦 (Yin Jin)"),
    "shenlong/zhang.c":("2.112", "张淡月 (Zhang Danyue)"),
}

# LPC file order matches section order 2.108-2.112
FILE_ORDER = [
    "shenlong/lu.c",
    "shenlong/shou.c",
    "shenlong/su.c",
    "shenlong/yin.c",
    "shenlong/zhang.c",
]

# ---------------------------------------------------------------------------
# Hand-written attempt_apprentice narrative blocks (LPC authoritative)
# All 5: attempt_apprentice does NOT call permit_recruit; directly refuses.
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    "shenlong/lu.c": (
        [
            "- LPC `lu.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit(ob)`**，直接拒绝：",
            "  `command(\"sigh\")` + `command(\"say 老夫忙得很，现不收徒。\")`；不收任何徒弟。",
            "  UCL 无 `apprentice` 数值门槛块（无 `permit_recruit`/`min_shen`/`min_skills`）；`permit_recruit_first=false`。",
        ],
        "> 陆高轩为神龙教军师（gen=0，闲散教众），**不收徒弟**（LPC 直接拒绝，不调用 `permit_recruit`）。UCL 虽有 `teach` 块，但受 LPC 门控不生效。",
    ),
    "shenlong/shou.c": (
        [
            "- LPC `shou.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit(ob)`**，直接拒绝：",
            "  `command(\"say 滚！少在大爷面前瞎晃。\")`；不收任何徒弟。",
            "  UCL 无 `apprentice` 数值门槛块；`permit_recruit_first=false`。",
        ],
        "> 瘦头陀为神龙教右护法（gen=0，闲散教众），**不收徒弟**（LPC 直接拒绝，不调用 `permit_recruit`）。UCL 虽有 `teach` 块，但受 LPC 门控不生效。",
    ),
    "shenlong/su.c": (
        [
            "- LPC `su.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit(ob)`**，直接拒绝：",
            "  `command(\"say 对不起，我神龙教不对外收徒。\")` + `return 0`；不收任何徒弟。",
            "  UCL 无 `apprentice` 数值门槛块；`permit_recruit_first=false`。",
        ],
        "> 苏荃为神龙教教主夫人（gen=1，教主夫人），**不收徒弟**（LPC 直接拒绝，不调用 `permit_recruit`）。UCL 虽有 `teach` 块，但受 LPC 门控不生效。",
    ),
    "shenlong/yin.c": (
        [
            "- LPC `yin.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit(ob)`**，直接拒绝：",
            "  `command(\"say 除了文武仁圣的洪教主，谁有资格收徒？\")` + `return`；不收任何徒弟。",
            "  UCL 无 `apprentice` 数值门槛块；`permit_recruit_first=false`。",
        ],
        "> 殷锦为神龙教黄龙使（gen=0，长老），**不收徒弟**（LPC 直接拒绝，不调用 `permit_recruit`）。UCL 虽有 `teach` 块，但受 LPC 门控不生效。",
    ),
    "shenlong/zhang.c": (
        [
            "- LPC `zhang.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit(ob)`**，直接拒绝：",
            "  `command(\"say 你走开！别烦我！\")` + `return`；不收任何徒弟。",
            "  UCL 无 `teach` 块，亦无 `apprentice` 数值门槛块；`permit_recruit_first=false`。",
        ],
        "> 张淡月为神龙教黑龙使（gen=0，长老），**不收徒弟**（LPC 直接拒绝，不调用 `permit_recruit`）。无 `teach` 块，不授武功。",
    ),
}


def skill_table(e, label):
    rows = [f"| {label} |", "|------|------|"]
    for s in e["set_skill"]:
        rows.append(f"| {s['skill']} | {s['level']} |")
    return "\n".join(rows)


def no_teach_lines(e):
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


def inquiry_lines(e):
    fname = e["file"]
    topics = e["inquiry_topics"] or []
    if not topics:
        return ["- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。", ""]
    out = []
    n = 0
    for topic_name, fn in topics:
        n += 1
        if fname == "shenlong/lu.c" and fn == "me":
            out.append(f"  {n}. `{topic_name}` → 普通问询（UCL 值 \"inquire about me (unimplemented)\"，非武功绝招，未实现）")
        else:
            out.append(f"  {n}. `{topic_name}` → 普通问询（`ask_{fn}()`，非武功绝招）")
    return out + [""]


lines = []

for fname in FILE_ORDER:
    e = shenlong[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]

    lines.append(f"### {sec_num} 神龙教 (Shenlong Sect) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{display_name.split(' (')[0]}")
    lines.append("**位置**：神龙教（room ID 待 clone_lib.ucl 与 room 文件核对）")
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
    lines.append(f"#### {display_name.split(' (')[0]} ({ucl_id or fname.replace('.c','')}) 自身武功 (LPC `{fname}`)")
    lines.append("")
    lines.append(skill_table(e, "武功 | 等级"))
    lines.append("")
    lines.append("#### 不可学习 (no_teach)")
    lines.append("")
    for line in no_teach_lines(e):
        lines.append(line)
    lines.append("")
    lines.append("#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`")
    lines.append("")
    for line in inquiry_lines(e):
        lines.append(line)
    lines.append("---")
    lines.append("")

OUT.write_text(annotate_markdown("\n".join(lines)), encoding="utf-8")
print(f"Wrote {OUT} ({len(lines)} lines)")
