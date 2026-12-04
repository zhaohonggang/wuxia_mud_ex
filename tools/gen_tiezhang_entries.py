#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1598: render 铁掌帮 2 undocumented F_MASTER NPCs into doc-ready markdown (### 2.135-2.136).

Tables for `set_skill` (自身武功) and `no_teach` are emitted directly from tools/master_skills_raw.json.
`teach_skills` for both NPCs are sourced from `data/world/clone_lib.ucl` `teach` 块 (verified against UCL reads):
- tiezhang_qiuqianren (line 52950): 18 items, all gongxian=0; no no_teach block
- tiezhang_qiuqianzhang (line 53393): 13 items, all gongxian=0; no_teach: tie_zhang
全部 2 位 LPC `attempt_apprentice(object me)` 非空（自定义 LPC 收徒逻辑）：先 `permit_recruit(me)`，再按 LPC 数字门（max_shen 上限/evil 门派，min_exp/force/strike），达标后 `recruit`。
UCL `apprentice` 块：`permit_recruit=true`，`no_min_shen=true`，`max_shen` 为上限（铁掌帮为邪派，shen 越低越好），`min_skills` 为 AND 门（qiuqianren 有，qiuqianzhang 无），`recruit_skill_order` 仅 qiuqianren 有 ["force","strike"]。
两者均有 `allow_families=["绝情谷"]`、`allow_master_name="裘千尺"`、`defer_family="绝情谷"`、`defer_master_name="裘千尺"`、`defer_continue=true`（绝情谷裘千尺门下先 defer，转由裘千尺/裘千仞考察）。
绝招：JSON `teach_pfm` 非空；`inquiry_topics` 均为 []（无 ask_skill1-4 函数），绝招授予走 UCL `inquiries` 块（sect_master_grant / quest_lilian），gate_order="lpc_masterd"。
"""
import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
tiezhang = {e["file"]: e for e in RAW if e["family"] == "铁掌帮" and e["file"].startswith("tiezhang/")}
assert len(tiezhang) == 2, len(tiezhang)

FILE_ORDER = [
    "tiezhang/qiuqianren.c",
    "tiezhang/qiuqianzhang.c",
]
for f in FILE_ORDER:
    assert f in tiezhang, f

OUT = Path("tools/tiezhang_entries_generated.md")

# ---------------------------------------------------------------------------
# UCL `teach.teach_skills` (verified against UCL reads). gongxian=0 for all.
# Keyed by UCL character ID. Each: (武功, 可教上限, 消费贡献度)
# ---------------------------------------------------------------------------
TEACH_SKILLS = {
    "tiezhang_qiuqianren": [
        ("force", 280, 0), ("tiezhang_xinfa", 280, 0), ("tianlei_shengong", 280, 0), ("dodge", 320, 0),
        ("dengping_dushui", 320, 0), ("strike", 320, 0), ("parry", 280, 0), ("tie_zhang", 320, 0),
        ("chuanxin_zhang", 280, 0), ("cuff", 280, 0), ("tiexian_quan", 280, 0), ("unarmed", 280, 0),
        ("feilong_zhang", 260, 0), ("staff", 260, 0), ("blade", 260, 0), ("tianlei_dao", 260, 0),
        ("literate", 200, 0), ("martial_cognize", 200, 0),
    ],
    "tiezhang_qiuqianzhang": [
        ("force", 100, 0), ("tiezhang_xinfa", 100, 0), ("dodge", 120, 0), ("lingxu_bu", 120, 0),
        ("strike", 120, 0), ("parry", 120, 0), ("tongbi_zhang", 120, 0), ("tie_zhang", 120, 0),
        ("chuanxin_zhang", 120, 0), ("feilong_zhang", 120, 0), ("guyue_chan", 120, 0), ("staff", 100, 0),
        ("literate", 80, 0), ("martial_cognize", 80, 0),
    ],
}

# ---------------------------------------------------------------------------
# UCL `teach.no_teach` (verified against UCL reads + LPC `set("no_teach/...")`).
# Keyed by UCL character ID. Only tiezhang_qiuqianzhang has one.
# ---------------------------------------------------------------------------
NO_TEACH_UCL = {
    "tiezhang_qiuqianzhang": [
        ("tie_zhang", "嘿嘿嘿，这玩意不厉害，我的通臂六合掌才是武林绝学，你还是用心练这个吧。"),
    ],
}

# UCL character IDs
UCL_ID = {
    "tiezhang/qiuqianren.c": "tiezhang_qiuqianren",
    "tiezhang/qiuqianzhang.c": "tiezhang_qiuqianzhang",
}

SECTION_TITLES = {
    "tiezhang/qiuqianren.c":   ("2.135", "裘千仞 (Qiu Qianren)"),
    "tiezhang/qiuqianzhang.c": ("2.136", "裘千丈 (Qiu Qianzhang)"),
}

# ---------------------------------------------------------------------------
# Hand-written recruitment narrative blocks (LPC authoritative)
# Both: custom LPC `attempt_apprentice(object me)` (non-null). Recruitment =
# `permit_recruit(me)` first, then 绝情谷+裘千尺 defer 逻辑，再按 shen 上限/exp/force/strike 数字门，
# 达标后 `recruit`。UCL `apprentice` 块镜像这些门控；`min_skills` 为 AND（qiuqianren 有，qiuqianzhang 无）。
# 铁掌帮为邪派（shen_type=-1），门控用 max_shen 上限（shen 越低越好），而非 min_shen 下限。
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    'tiezhang/qiuqianren.c': (
        [
            '- LPC `qiuqianren.c` 自定义 `attempt_apprentice(object me)`（非 null）：先 `permit_recruit(me)`，失败直接 return；若玩家为 绝情谷 且师父为裘千尺，则 `nod`、`say` 同意并设 `move_party/绝情谷--铁掌帮` 标记（defer 由裘千尺考察）；依次检查 shen > -60000（拒，需足够邪恶）、combat_exp < 500000（拒）、force < 220（拒）、strike < 160（拒），全部达标后 `say` 同意并 `recruit`。',
            '  UCL `apprentice` 块：`permit_recruit=true`，`no_min_shen=true`，`max_shen=-60000`（shen 必须 ≤ -60000），`min_exp=500000`，`min_skills={force:220, strike:160}`（AND 门，全部达标），`recruit_skill_order=["force","strike"]`，`allow_families=["绝情谷"]`，`allow_master_name="裘千尺"`，`defer_family="绝情谷"`，`defer_master_name="裘千尺"`，`defer_continue=true`，`delete_mark_on_accept=true`。',
            '  门神：侠义值 shen ≤ -60000（邪派，越低越好）；江湖经验 ≥ 500,000；内功 force ≥ 220；掌法 strike ≥ 160。绝情谷裘千尺门下先 defer，转由裘千仞考察。',
        ],
        '> 裘千仞（铁掌水上漂）为铁掌帮帮主（gen 14，shen_type=-1 邪派）。**收徒**（`permit_recruit=true`，`shen<=-60000`，`exp>=500000`，`force>=220`，`strike>=160`，AND 门；绝情谷裘千尺门下 defer 并设移门标记）。UCL 有 `teach` 块（18 项武功，gongxian=0）；问询「掌心雷/九穹绝刹掌/龙影掌/五指刀/阴阳磨/春雷炸空/五雷连闪」→ `sect_master_grant` 授予绝招；「历练/历炼/锻炼」→ `quest_lilian` 师傅历练任务，gate_order `lpc_masterd`。',
    ),
    'tiezhang/qiuqianzhang.c': (
        [
            '- LPC `qiuqianzhang.c` 自定义 `attempt_apprentice(object me)`（非 null）：先 `permit_recruit(me)`，失败直接 return；若玩家为 绝情谷 且师父为裘千尺，则 `yi`、`say` 表示无法做主并建议去找二弟（defer/return）；依次检查 shen > 0（拒，需 shen ≤ 0，中立或邪恶），达标后 `say` 同意并 `recruit`。',
            '  UCL `apprentice` 块：`permit_recruit=true`，`no_min_shen=true`，`max_shen=0`（shen 必须 ≤ 0），无 min_exp、无 min_skills，`allow_families=["绝情谷"]`，`allow_master_name="裘千尺"`，`defer_family="绝情谷"`，`defer_master_name="裘千尺"`，`defer_continue=true`。',
            '  门神：侠义值 shen ≤ 0（中立或邪恶）。绝情谷裘千尺门下先 defer，建议去找二弟裘千仞。',
        ],
        '> 裘千丈为铁掌帮弟子（gen 15，shen_type=-1 邪派，裘千仞二弟）。**收徒**（`permit_recruit=true`，`shen<=0`，无经验/技能门槛；绝情谷裘千尺门下 defer 并建议找二弟）。UCL 有 `teach` 块（13 项武功，gongxian=0）+`no_teach`（tie-zhang 铁掌不授，推荐通臂六合掌）；问询「孤雁出群/皓月惊空/龙飞势」→ `sect_master_grant` 授予绝招，gate_order `lpc_masterd`。',
    ),
}

# ---------------------------------------------------------------------------
# Per-NPC inquiry topic descriptions (from UCL `inquiries` + JSON `teach_pfm`).
# Keyed by LPC file. Each value: list of (topic_name, description).
# inquiry_topics 均为 []（无 ask_skill1-4），绝招授予走 UCL inquiries 块。
# ---------------------------------------------------------------------------
INQUIRY_ENTRIES = {
    "tiezhang/qiuqianren.c": [
        ("掌心雷", '→ `sect_master_grant` 授予 `tie-zhang/lei`（铁掌绝招「掌心雷」），gate_order `lpc_masterd`，min_gongxian=600，需 tie_zhang≥160，force≥220，max_neili≥2200，max_shen≤-65000'),
        ("九穹绝刹掌", '→ `sect_master_grant` 授予 `tie-zhang/juesha`（铁掌绝招「九穹绝刹掌」），gate_order `lpc_masterd`，min_gongxian=800，需 tie_zhang≥200，force≥300，max_neili≥2200，max_shen≤-85000'),
        ("龙影掌", '→ `sect_master_grant` 授予 `tie-zhang/long`（铁掌绝招「龙影掌」），gate_order `lpc_masterd`，min_gongxian=300，需 tie_zhang≥100，force≥80，max_neili≥1300，max_shen≤-60000'),
        ("五指刀", '→ `sect_master_grant` 授予 `tie-zhang/dao`（铁掌绝招「五指刀」），gate_order `lpc_masterd`，min_gongxian=700，需 tie_zhang≥180，force≥260，max_neili≥2500，max_shen≤-90000'),
        ("阴阳磨", '→ `sect_master_grant` 授予 `tie-zhang/yin`（铁掌绝招「阴阳磨」），gate_order `lpc_masterd`，min_gongxian=900，需 tie_zhang≥220，force≥300，max_neili≥3500，max_shen≤-95000'),
        ("春雷炸空", '→ `sect_master_grant` 授予 `tianlei-dao/zha`（天雷绝刀绝招「春雷炸空」），gate_order `lpc_masterd`，min_gongxian=600，需 tianlei_dao≥150，force≥140，max_neili≥1500，max_shen≤-75000'),
        ("五雷连闪", '→ `sect_master_grant` 授予 `tianlei-dao/shan`（天雷绝刀绝招「五雷连闪」），gate_order `lpc_masterd`，min_gongxian=600，需 tianlei_dao≥150，force≥150，max_neili≥1500，max_shen≤-75000'),
        ("历练 / 历炼 / 锻炼", '→ `quest_lilian` 师傅历练任务（min_combat_exp=50000，min_score=100，完成后赠地图册）'),
    ],
    "tiezhang/qiuqianzhang.c": [
        ("孤雁出群", '→ `sect_master_grant` 授予 `tongbi-zhang/chu`（通臂六合掌绝招「孤雁出群」），gate_order `lpc_masterd`，min_gongxian=60，需 tongbi_zhang≥80，force≥40，max_shen≤-5000'),
        ("皓月惊空", '→ `sect_master_grant` 授予 `guyue-chan/jing`（孤月铲法绝招「皓月惊空」），gate_order `lpc_masterd`，min_gongxian=80，需 guyue_chan≥80，force≥40，max_shen≤-8000'),
        ("龙飞势", '→ `sect_master_grant` 授予 `feilong-zhang/fei`（飞龙掌绝招「龙飞势」），gate_order `lpc_masterd`，min_gongxian=400，需 feilong_zhang≥160，force≥240，max_neili≥2500，max_shen≤-20000'),
    ],
}


def skill_table(e, label):
    rows = [f"| {label} |", "|------|------|"]
    for s in e["set_skill"]:
        rows.append(f"| {s['skill']} | {s['level']} |")
    return "\n".join(rows)


def no_teach_lines(ucl_id, e):
    skills = NO_TEACH_UCL.get(ucl_id) or e["no_teach"]
    if not skills:
        return ["- 无 `no_teach`。", ""]
    out = []
    if isinstance(skills[0], tuple):
        for sk, raw in skills:
            out.append(f"- `{sk}` — LPC `set(\"no_teach/{sk}\", \"{raw}\")` 确认。")
    else:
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
    e = tiezhang[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]
    short_name = display_name.split(' (')[0]

    lines.append(f"### {sec_num} 铁掌帮 (Tiezhang) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{short_name}")
    lines.append("**位置**：铁掌帮（room ID 待 clone_lib.ucl 与 room 文件核对）")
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
