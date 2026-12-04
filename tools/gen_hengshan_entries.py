#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1597: render 衡山 4 undocumented F_MASTER NPCs into doc-ready markdown (### 2.131-2.134).

Tables for `set_skill` (自身武功) and `no_teach` are emitted directly from tools/master_skills_raw.json.
`teach_skills` for all 4 NPCs are sourced from `data/world/clone_lib.ucl` `teach` 块 (verified against UCL reads):
- henshan_lu   (line 22157): 15 items, all gongxian=0; no_teach: zhenyue_jue
- henshan_mi   (line 22308): 13 items, all gongxian=0; no no_teach block
- henshan_mo   (line 22429): 20 items, all gongxian=0; no no_teach block
- henshan_xiang(line 22714): 14 items, all gongxian=0; no no_teach block
全部 4 位 LPC `attempt_apprentice(object ob)` 非空（自定义 LPC 收徒逻辑）：先 `permit_recruit(ob)`，再按 LPC 数字门（shen/exp/henshan-jian/force），达标后 `recruit`。
UCL `apprentice` 块：`permit_recruit=true`，`min_skills` 为 AND 门（henshan_jian + force），`recruit_skill_order=["henshan-jian","force"]`。
绝招：JSON `teach_pfm` 非空；`inquiry_topics` 均为 []（无 ask_skill1-4 函数），绝招授予走 UCL `inquiries` 块（sect_master_grant / quest_lilian / give_item），gate_order="lpc_masterd"。
"""
import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
hengshan = {e["file"]: e for e in RAW if e["family"] == "衡山派" and e["file"].startswith("henshan/")}
assert len(hengshan) == 4, len(hengshan)

FILE_ORDER = [
    "henshan/lu.c",
    "henshan/mi.c",
    "henshan/mo.c",
    "henshan/xiang.c",
]
for f in FILE_ORDER:
    assert f in hengshan, f

OUT = Path("tools/hengshan_entries_generated.md")

# ---------------------------------------------------------------------------
# UCL `teach.teach_skills` (verified against UCL reads). gongxian=0 for all.
# Keyed by UCL character ID. Each: (武功, 可教上限, 消费贡献度)
# ---------------------------------------------------------------------------
TEACH_SKILLS = {
    "henshan_lu": [
        ("force", 140, 0), ("henshan_xinfa", 140, 0), ("dodge", 140, 0), ("henshan_shenfa", 140, 0),
        ("cuff", 140, 0), ("henshan_quan", 140, 0), ("sword", 160, 0), ("henshan_jian", 160, 0),
        ("tianzhu_jian", 160, 0), ("zigai_jian", 140, 0), ("strike", 140, 0), ("biluo_zhang", 140, 0),
        ("parry", 140, 0), ("literate", 140, 0), ("martial_cognize", 120, 0),
    ],
    "henshan_mi": [
        ("force", 100, 0), ("henshan_xinfa", 100, 0), ("dodge", 80, 0), ("henshan_shenfa", 80, 0),
        ("cuff", 80, 0), ("henshan_quan", 80, 0), ("strike", 80, 0), ("biluo_zhang", 80, 0),
        ("sword", 100, 0), ("henshan_jian", 100, 0), ("parry", 80, 0), ("literate", 100, 0),
        ("martial_cognize", 80, 0),
    ],
    "henshan_mo": [
        ("force", 240, 0), ("henshan_xinfa", 240, 0), ("zhenyue_jue", 240, 0), ("dodge", 240, 0),
        ("henshan_shenfa", 240, 0), ("cuff", 240, 0), ("henshan_quan", 240, 0), ("sword", 260, 0),
        ("henshan_jian", 260, 0), ("tianzhu_jian", 260, 0), ("zigai_jian", 260, 0), ("furong_jian", 260, 0),
        ("shilin_jian", 260, 0), ("strike", 240, 0), ("biluo_zhang", 240, 0), ("liuyun_zhang", 240, 0),
        ("parry", 240, 0), ("literate", 240, 0), ("tanqin_jifa", 300, 0), ("xiaoxiang_yeyu", 300, 0),
        ("martial_cognize", 220, 0),
    ],
    "henshan_xiang": [
        ("force", 100, 0), ("henshan_xinfa", 100, 0), ("dodge", 100, 0), ("henshan_shenfa", 100, 0),
        ("cuff", 120, 0), ("henshan_quan", 120, 0), ("sword", 120, 0), ("henshan_jian", 120, 0),
        ("zigai_jian", 120, 0), ("strike", 100, 0), ("biluo_zhang", 100, 0), ("parry", 100, 0),
        ("literate", 100, 0), ("martial_cognize", 80, 0),
    ],
}

# ---------------------------------------------------------------------------
# ---------------------------------------------------------------------------
# UCL `teach.no_teach` (verified against UCL reads + LPC `set("no_teach/...")`).
# Keyed by UCL character ID. Each: (武功, LPC 原文). Only henshan_lu has one.
# ---------------------------------------------------------------------------
NO_TEACH_UCL = {
    "henshan_lu": [
        ("zhenyue_jue", "这门内功我也是刚练不久，生疏得紧。"),
    ],
}

# UCL character IDs
# ---------------------------------------------------------------------------
UCL_ID = {
    "henshan/lu.c": "henshan_lu",
    "henshan/mi.c": "henshan_mi",
    "henshan/mo.c": "henshan_mo",
    "henshan/xiang.c": "henshan_xiang",
}

SECTION_TITLES = {
    "henshan/lu.c":   ("2.131", "鲁连荣 (Lu Lianrong)"),
    "henshan/mi.c":   ("2.132", "米为义 (Mi Weiyi)"),
    "henshan/mo.c":   ("2.133", "莫大 (Mo Da)"),
    "henshan/xiang.c":("2.134", "向大年 (Xiang Danian)"),
}

# ---------------------------------------------------------------------------
# Hand-written recruitment narrative blocks (LPC authoritative)
# All 4: custom LPC `attempt_apprentice(object ob)` (non-null). Recruitment =
# `permit_recruit(ob)` first, then LPC numeric gates (shen/exp/henshan-jian/force),
# then `recruit`. UCL `apprentice` block mirrors these gates; `min_skills` is AND.
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    'henshan/lu.c': (
        [
            '- LPC `lu.c` 自定义 `attempt_apprentice(object ob)`（非 null）：先 `permit_recruit(ob)`，失败直接 return；依次检查 shen≥5000、combat_exp≥50000、henshan-jian≥50、force≥100，全部达标后 `say` 同意并 `recruit`。',
            '  UCL `apprentice` 块：`permit_recruit=true`，`min_shen=5000`，`min_exp=50000`，`min_skills={henshan_jian:50, force:100}`（AND 门，全部达标），`recruit_skill_order=["henshan-jian","force"]`。',
            '  门神：侠义值 shen ≥ 5000；江湖经验 ≥ 50,000；衡山剑法 henshan-jian ≥ 50；内功 force ≥ 100。',
        ],
        '> 鲁连荣（金眼雕）为衡山派四弟子（gen 14）。**收徒**（`permit_recruit=true`，`shen>=5000`，`exp>=50000`，`henshan-jian>=50`，`force>=100`，AND 门）。UCL 有 `teach` 块（15 项武功，gongxian=0）+`no_teach`（zhenyue-jue 镇岳诀不授）；问询「幻剑式」→ `henshan-jian/huan` 绝招，「烟云锁身」→ `tianzhu-jian/suo` 绝招，gate_order `lpc_masterd`。',
    ),
    'henshan/mi.c': (
        [
            '- LPC `mi.c` 自定义 `attempt_apprentice(object ob)`（非 null）：先 `permit_recruit(ob)`；若玩家 `family/master_id == "xiang danian"`（已拜向大年为师）则拒绝；若 shen<0 拒绝；否则 `say` 同意并 `recruit`。',
            '  UCL `apprentice` 块：`permit_recruit=true`，`min_shen=0`（shen<0 按 `min_shen_deny` 拒绝），`reject_master_name="xiang danian"`，无 min_exp、无 min_skills。',
            '  门神：侠义值 shen ≥ 0；未拜向大年（xiang danian）为师。',
        ],
        '> 米为义为衡山派弟子（gen 15）。**收徒**（`permit_recruit=true`，`shen>=0`，未拜向大年为师）。UCL 有 `teach` 块（13 项武功，gongxian=0）；问询「青天揽日月」→ `henshan-quan/lan` 绝招，gate_order `lpc_masterd`。',
    ),
    'henshan/mo.c': (
        [
            '- LPC `mo.c` 自定义 `attempt_apprentice(object ob)`（非 null）：先 `permit_recruit(ob)`，失败直接 return；依次检查 shen≥40000、combat_exp≥300000、henshan-jian≥120、force≥180，全部达标后 `nod`、`say` 同意并 `recruit`。',
            '  UCL `apprentice` 块：`permit_recruit=true`，`min_shen=40000`，`min_exp=300000`，`min_skills={henshan_jian:120, force:180}`（AND 门，全部达标），`recruit_skill_order=["henshan-jian","force"]`。',
            '  门神：侠义值 shen ≥ 40000；江湖经验 ≥ 300,000；衡山剑法 henshan-jian ≥ 120；内功 force ≥ 180。',
        ],
        '> 莫大（潇湘夜雨）为衡山派掌门（gen 13）。**收徒**（`permit_recruit=true`，`shen>=40000`，`exp>=300000`，`henshan-jian>=120`，`force>=180`，AND 门）。UCL 有 `teach` 块（20 项武功，gongxian=0）；问询「紫盖回翔/落英纷飞/流云叠影/排山倒海」→ `sect_master_grant` 授予绝招；「历练/历炼/锻炼」→ `quest_lilian` 师傅历练任务；「镇岳尚方」→ `give_item` 赠予镇岳尚方宝剑，gate_order `lpc_masterd`。',
    ),
    'henshan/xiang.c': (
        [
            '- LPC `xiang.c` 自定义 `attempt_apprentice(object ob)`（非 null）：先 `permit_recruit(ob)`，失败直接 return；依次检查 shen≥2000、combat_exp≥20000、henshan-jian≥30、force≥80，全部达标后 `nod`、`say` 同意并 `recruit`。',
            '  UCL `apprentice` 块：`permit_recruit=true`，`min_shen=2000`，`min_exp=20000`，`min_skills={henshan_jian:30, force:80}`（AND 门，全部达标），`recruit_skill_order=["henshan-jian","force"]`。',
            '  门神：侠义值 shen ≥ 2000；江湖经验 ≥ 20,000；衡山剑法 henshan-jian ≥ 30；内功 force ≥ 80。',
        ],
        '> 向大年为衡山派弟子（gen 15，向师兄）。**收徒**（`permit_recruit=true`，`shen>=2000`，`exp>=20000`，`henshan-jian>=30`，`force>=80`，AND 门）。UCL 有 `teach` 块（14 项武功，gongxian=0）；问询「峰连碧罗」→ `biluo-zhang/lian` 绝招，gate_order `lpc_masterd`。',
    ),
}

# ---------------------------------------------------------------------------
# Per-NPC inquiry topic descriptions (from UCL `inquiries` + JSON `teach_pfm`).
# Keyed by LPC file. Each value: list of (topic_name, description).
# inquiry_topics 均为 []（无 ask_skill1-4），绝招授予走 UCL inquiries 块。
# ---------------------------------------------------------------------------
INQUIRY_ENTRIES = {
    "henshan/lu.c": [
        ("幻剑式", '→ `sect_master_grant` 授予 `henshan-jian/huan`（衡山剑法绝招「幻剑式」），gate_order `lpc_masterd`，min_gongxian=50，需 henshan-jian≥60，force≥80'),
        ("烟云锁身", '→ `sect_master_grant` 授予 `tianzhu-jian/suo`（天柱剑法绝招「烟云锁身」），gate_order `lpc_masterd`，min_gongxian=300，需 tianzhu-jian≥120，force≥150，dodge≥150'),
    ],
    "henshan/mi.c": [
        ("青天揽日月", '→ `sect_master_grant` 授予 `henshan-quan/lan`（衡山拳法绝招「青天揽日月」），gate_order `lpc_masterd`，min_gongxian=50，需 henshan-quan≥60，force≥80'),
    ],
    "henshan/mo.c": [
        ("紫盖回翔", '→ `sect_master_grant` 授予 `zigai-jian/hui`（紫盖剑法绝招「紫盖回翔」），gate_order `lpc_masterd`，min_gongxian=200，需 zigai-jian≥120，force≥150，dodge≥120'),
        ("落英纷飞", '→ `sect_master_grant` 授予 `shilin-jian/luo`（石廪剑法绝招「落英纷飞」），gate_order `lpc_masterd`，min_gongxian=500，需 shilin-jian≥120，force≥180'),
        ("流云叠影", '→ `sect_master_grant` 授予 `liuyun-zhang/die`（流云掌绝招「流云叠影」），gate_order `lpc_masterd`，min_gongxian=300，需 liuyun-zhang≥100，dodge≥150'),
        ("排山倒海", '→ `sect_master_grant` 授予 `liuyun-zhang/pai`（流云掌绝招「排山倒海」），gate_order `lpc_masterd`，min_gongxian=600，需 liuyun-zhang≥140，force≥180'),
        ("历练 / 历炼 / 锻炼", '→ `quest_lilian` 师傅历练任务（min_combat_exp=50000，min_score=100，完成后赠地图册）'),
        ("镇岳尚方", '→ `give_item` 赠予镇岳尚方宝剑（unique，master_id），min_shen=50000，需 henshan_jian≥120，master_deny: "这柄镇岳尚方乃我衡山镇派之宝，仅传直传弟子，你非我门下，休要妄求。"'),
    ],
    "henshan/xiang.c": [
        ("峰连碧罗", '→ `sect_master_grant` 授予 `biluo-zhang/lian`（碧罗掌绝招「峰连碧罗」），gate_order `lpc_masterd`，min_gongxian=200，需 biluo_zhang≥100，force≥120'),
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
    e = hengshan[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]
    short_name = display_name.split(' (')[0]

    lines.append(f"### {sec_num} 衡山 (Hengshan) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{short_name}")
    lines.append("**位置**：衡山（room ID 待 clone_lib.ucl 与 room 文件核对）")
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
