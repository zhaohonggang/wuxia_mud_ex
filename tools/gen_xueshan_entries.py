#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1591: render 大轮寺 5 undocumented F_MASTER NPCs into doc-ready markdown (### 2.97-2.101).

Tables for `set_skill` (自身武功) are emitted directly from tools/master_skills_raw.json.
`teach_skills` for 达尔巴/霍都 are sourced from `data/world/clone_lib.ucl` `teach` 块
(hand-coded below, verified against UCL reads at lines 60856-60877 / 61485-61507);
jiamu/lazhang/samu 无 `teach` 块（deny_all，仅开放「剃度/出家」入门话题）。
Narrative blocks (attempt_apprentice) are hand-written from LPC reads + UCL `apprentice` 块。

All 5 have empty `no_teach` and empty `teach_pfm`.
"""

import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
xueshan = {e["file"]: e for e in RAW if e["family"] == "大轮寺" and e["file"].startswith("xueshan/")}
assert len(xueshan) == 5, len(xueshan)

OUT = Path("tools/xueshan_entries_generated.md")

# ---------------------------------------------------------------------------
# ask_skill / inquiry -> (display name, pfm skill path) mapping for 大轮寺
# ---------------------------------------------------------------------------
SKILL_FN_MAP = {
    "xueshan/daerba.c": {
        "skill1": ("轰雷万钧", "dali-chu/hong"),
        "skill2": ("镇魂舞", "xiangmo-chu/zhen"),
    },
    "xueshan/huodu.c": {
        "skill1": ("破元通虚", "poxu-daxuefa/tong"),
    },
    # jiamu/lazhang/samu: inquiries are 入门/剃度话题 (for_join)，非武功绝招，无映射。
}

# UCL `teach.teach_skills` 入座条件（min_gongxian / max_shen / min_levels / cost_gongxian），
# 摘自 clone_lib.ucl inquiries 块，用于在绝招行下方标注授予门槛。
INQUIRY_CONDITIONS = {
    "xueshan/daerba.c": {
        "轰雷万钧": "贡献度>=100，善恶(shen)<=-3000，force>=120，dali_chu(无上大力杵)>=80，消耗贡献度100",
        "镇魂舞": "贡献度>=200，善恶(shen)<=-6000，force>=150，xiangmo_chu(金刚降魔杵)>=100，消耗贡献度200",
    },
    "xueshan/huodu.c": {
        "破元通虚": "贡献度>=400，善恶(shen)<=-10000，force>=160，poxu_daxuefa(破虚打穴法)>=120，消耗贡献度400",
    },
}

# ---------------------------------------------------------------------------
# teach_skills from clone_lib.ucl `teach` 块 (verified against UCL reads)
# Keyed by UCL character ID. None = 无 teach 块（不授武功，仅开放入门话题）。
# 每项: (武功, 可教上限, 消费贡献度)
# ---------------------------------------------------------------------------
TEACH_SKILLS = {
    "xueshan_daerba": [
        ("force", 60, 2), ("mizong_neigong", 60, 3), ("lamaism", 60, 2),
        ("dodge", 60, 2), ("shenkong_xing", 60, 3), ("hammer", 60, 2),
        ("dali_chu", 60, 3), ("parry", 60, 2), ("xiangmo_chu", 60, 3),
        ("hand", 60, 2), ("dashou_yin", 60, 3), ("cuff", 60, 2),
        ("yujiamu_quan", 60, 3), ("sanscrit", 60, 2), ("literate", 60, 2),
        ("martial_cognize", 60, 2),
    ],
    "xueshan_huodu": [
        ("force", 60, 2), ("mizong_neigong", 60, 3), ("lamaism", 60, 2),
        ("dodge", 60, 2), ("shenkong_xing", 60, 3), ("dagger", 60, 2),
        ("finger", 60, 3), ("poxu_daxuefa", 60, 3), ("sword", 60, 2),
        ("mingwang_jian", 60, 3), ("hand", 60, 2), ("dashou_yin", 60, 3),
        ("cuff", 60, 2), ("yujiamu_quan", 60, 3), ("sanscrit", 60, 2),
        ("literate", 60, 2), ("martial_cognize", 60, 2),
    ],
    "xueshan_jiamu": None,
    "xueshan_lazhang": None,
    "xueshan_samu": None,
}

# ---------------------------------------------------------------------------
# Hand-written attempt_apprentice narrative blocks (LPC + UCL authoritative)
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    "xueshan/daerba.c": (
        [
            "- LPC `daerba.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；",
            "  进一步要求：`gender == 男性`；`class == bonze`；`shen <= -3000`（`shen > -3000` 即拒绝）；`mizong-neigong >= 50`；`lamaism >= 30`；满足后 `command(\"recruit \" + ob->query(\"id\"))` 收徒。",
            "  UCL `apprentice` 块：`permit_recruit=true`，`gender=男性`，`require_class=bonze`，`max_shen=-3000`，`min_skills={mizong_neigong=50, lamaism=30}`。",
        ],
        "> 达尔巴为金轮法王大弟子（gen=2，弟子），收徒门槛中等（shen<=-3000，需出家男性，mizong-neigong>=50，lamaism>=30，需先通过 `permit_recruit`）。",
    ),
    "xueshan/huodu.c": (
        [
            "- LPC `huodu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；",
            "  进一步要求：`gender != 女性` 且 `gender == 男性`（即男性）；`class == bonze`；`shen <= -5000`（`shen > -5000` 即拒绝）；`mizong-neigong >= 50`；满足后 `command(\"recruit \" + ob->query(\"id\"))` 收徒。",
            "  UCL `apprentice` 块：`permit_recruit=true`，`gender=男性`，`require_class=bonze`，`max_shen=-5000`，`min_skills={mizong_neigong=50}`。",
        ],
        "> 霍都为金轮法王二弟子（gen=2，弟子），收徒门槛中等（shen<=-5000，需出家男性，mizong-neigong>=50，需先通过 `permit_recruit`）。",
    ),
    "xueshan/jiamu.c": (
        [
            "- LPC `jiamu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；随后直接拒绝：`command(\"say 贫僧只研佛法，并不收徒。\")`；不收任何徒弟。",
            "  UCL `apprentice` 块：`deny_all=true`，`deny_msg=\"贫僧只研佛法，并不收徒。\"`。ex 端 `apprentice` 块应标记为不可收徒。",
        ],
        "> 嘉木活佛为大轮寺高僧（gen=2，弟子），**不收徒弟**（先通过 `permit_recruit` 再拒绝），仅开放「剃度/出家」入门话题。",
    ),
    "xueshan/lazhang.c": (
        [
            "- LPC `lazhang.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；随后直接拒绝：`command(\"say 贫僧只研佛法，并不收徒。\")`；不收任何徒弟。",
            "  UCL `apprentice` 块：`deny_all=true`，`deny_msg=\"贫僧只研佛法，并不收徒。\"`。ex 端 `apprentice` 块应标记为不可收徒。",
        ],
        "> 拉章活佛为大轮寺高僧（gen=2，弟子），**不收徒弟**（先通过 `permit_recruit` 再拒绝），仅开放「剃度/出家」入门话题。",
    ),
    "xueshan/samu.c": (
        [
            "- LPC `samu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；随后直接拒绝：`command(\"say 贫僧只研佛法，并不收徒。\")`；不收任何徒弟。",
            "  UCL `apprentice` 块：`deny_all=true`，`deny_msg=\"贫僧只研佛法，并不收徒。\"`。ex 端 `apprentice` 块应标记为不可收徒。",
        ],
        "> 萨木活佛为大轮寺高僧（gen=2，弟子），**不收徒弟**（先通过 `permit_recruit` 再拒绝），仅开放「剃度/出家」入门话题。",
    ),
}

# ---------------------------------------------------------------------------
# UCL character IDs
# ---------------------------------------------------------------------------
UCL_ID = {
    "xueshan/daerba.c": "xueshan_daerba",
    "xueshan/huodu.c": "xueshan_huodu",
    "xueshan/jiamu.c": "xueshan_jiamu",
    "xueshan/lazhang.c": "xueshan_lazhang",
    "xueshan/samu.c": "xueshan_samu",
}

SECTION_TITLES = {
    "xueshan/daerba.c":  ("2.97", "达尔巴 (Da Erba)"),
    "xueshan/huodu.c":   ("2.98", "霍都 (Huo Du)"),
    "xueshan/jiamu.c":   ("2.99", "嘉木活佛 (Jia Mu Huofo)"),
    "xueshan/lazhang.c": ("2.100", "拉章活佛 (La Zhang Huofo)"),
    "xueshan/samu.c":    ("2.101", "萨木活佛 (Sa Mu Huofo)"),
}

# LPC file order matches section order 2.97-2.101
FILE_ORDER = [
    "xueshan/daerba.c",
    "xueshan/huodu.c",
    "xueshan/jiamu.c",
    "xueshan/lazhang.c",
    "xueshan/samu.c",
]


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
        return ["- 无 `teach` 块，不授武功（仅开放「剃度/出家」入门话题）。", ""]
    rows = ["| 武功 | 可教上限 | 消费贡献度 |", "|------|----------|----------|"]
    for sk, mx, gx in skills:
        rows.append(f"| {sk} | {mx} | {gx} |")
    return rows + [""]


def inquiry_lines(e):
    topics = e["inquiry_topics"] or []
    if not topics:
        return ["- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。", ""]
    out = []
    mapping = SKILL_FN_MAP.get(e["file"], {})
    conditions = INQUIRY_CONDITIONS.get(e["file"], {})
    n = 0
    for topic_name, fn in topics:
        if fn == "for_join":
            n += 1
            out.append(f"  {n}. `{topic_name}` → 入门/剃度话题（`for_join`，非武功绝招）")
        elif fn in mapping:
            display_name, pfm = mapping[fn]
            n += 1
            cond = conditions.get(display_name, "")
            cond_str = f" —— {cond}" if cond else ""
            out.append(f"  {n}. `{display_name}` → `ask_{fn}()`（`{pfm}`）{cond_str}")
        else:
            n += 1
            out.append(f"  {n}. `{topic_name}` → `ask_{fn}()`")
    if not out:
        return ["- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。", ""]
    return out + [""]


lines = []

for fname in FILE_ORDER:
    e = xueshan[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]

    lines.append(f"### {sec_num} 大轮寺 (Xueshan / Great Wheel Temple) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{display_name.split(' (')[0]}")
    lines.append("**位置**：大轮寺（room ID 待 clone_lib.ucl 与 room 文件核对）")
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
    if TEACH_SKILLS.get(ucl_id):
        lines.extend(teach_table(ucl_id))
    else:
        lines.append("- 无 `teach` 块，不授武功（仅开放「剃度/出家」入门话题）。")
        lines.append("")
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
