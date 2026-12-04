#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1606: render 慕容世家 2 undocumented F_MASTER NPCs into doc-ready markdown (### 2.150-2.151).

慕容世家 2 位：
- 慕容博 (murong/murongbo.c, murongbo, gen 15, 庄主，男性)：自定义 attempt_apprentice，permit_recruit_first=true；
  shen > -36000 拒绝（阴面，shen <= -36000 才行），combat_exp < 500000 拒绝，douzhuan-xingyi < 130 拒绝，
  murong-xinfa < 120 拒绝，dodge < 200 拒绝，达标后 haha/pat/recruit。教 5 项绝招（斗转星移/七星指穴/幽冥剑气/
  金刚剑气/参合剑气）+ 给「琥珀神环」+ 历练/历炼/锻炼任务。
- 慕容复 (murong/murongfu.c, murongfu, gen 16, 传人，男性)：自定义 attempt_apprentice，permit_recruit_first=true；
  shen > 0 拒绝（阴面，shen <= 0 才行），达标后 nod/recruit。教 3 项绝招（摘星式/剑转七星/风雨交加）。

UCL：慕容博/慕容复**无独立 `characters` 块**（只有慕容龙城 murong_longcheng 有，已在 §2.23 有条目），
故无 teach/apprentice/inquiries UCL 块。set_skill / no_teach / teach_pfm 来自 tools/master_skills_raw.json。
绝招授予通过 LPC accept_ask / MASTER_D->teach_pfm 实现（非 UCL inquiries 块）。

Tables for `set_skill` (自身武功) are emitted directly from tools/master_skills_raw.json.
"""
import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
murong = {e["file"]: e for e in RAW if e.get("family") == "慕容世家"}
assert len(murong) == 2, len(murong)

FILE_ORDER = [
    "murong/murongbo.c",
    "murong/murongfu.c",
]
for f in FILE_ORDER:
    assert f in murong, f

OUT = Path("tools/murong_entries_generated.md")

# UCL character IDs (无独立块)
UCL_ID = {
    "murong/murongbo.c": None,
    "murong/murongfu.c": None,
}

SECTION_TITLES = {
    "murong/murongbo.c":   ("2.150", "慕容博 (Murong Bo)"),
    "murong/murongfu.c": ("2.151", "慕容复 (Murong Fu)"),
}

# ---------------------------------------------------------------------------
# Hand-written recruitment narrative blocks (LPC + UCL authoritative)
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    'murong/murongbo.c': (
        [
            '- LPC `murong/murongbo.c` 自定义 `attempt_apprentice`（非 null），`permit_recruit_first=true`：先 `permit_recruit(ob)`，失败直接 return；再按顺序检查：shen > -36000 拒绝（「我慕容博向来不与你们这些所谓正道人士交往。」）、combat_exp < 500000 拒绝、douzhuan-xingyi < 130 拒绝、murong-xinfa < 120 拒绝、dodge < 200 拒绝，达标后 `haha`、`pat`、`recruit` 并广播「慕容博大喜：我们慕容家真是英才迭出，复国有望啊！」',
            '  UCL: 无独立 `characters` 块，无 `teach`、`apprentice`、`inquiries` 块。',
            '  门神：阴面门派（shen <= -36000 方可），江湖经验 >= 500,000，斗转星移 >= 130，慕容心法 >= 120，躲闪 >= 200。收徒后无 class 强制。',
        ],
        '> 慕容博为慕容世家 gen=15 庄主（男性）。**收徒**（阴面：shen <= -36000，exp >= 500000，douzhuan-xingyi >= 130，murong-xinfa >= 120，dodge >= 200）。UCL 无 `teach` 块，不授常规武功；无 `no_teach`。绝招通过 LPC accept_ask / `teach_pfm` 授予：斗转星移/七星指穴/幽冥剑气/金刚剑气/参合剑气（各需 gongxian + shen 门控）；另给「琥珀神环」（give_item，master_id）+ 开放「历练/历炼/锻炼」任务。自身武功 52 项（见下表）。',
    ),
    'murong/murongfu.c': (
        [
            '- LPC `murong/murongfu.c` 自定义 `attempt_apprentice`（非 null），`permit_recruit_first=true`：先 `permit_recruit(ob)`，失败直接 return；再检查 shen > 0 拒绝（「我慕容世家向来不和你们这些所谓正道人士交往。」），达标后 `nod`、`say` 同意、`recruit`。',
            '  UCL: 无独立 `characters` 块，无 `teach`、`apprentice`、`inquiries` 块。',
            '  门神：阴面门派（shen <= 0 方可），无 min_exp/技能额外门控（permit_recruit 通过即可）。收徒后无 class 强制。',
        ],
        '> 慕容复为慕容世家 gen=16 传人（男性）。**收徒**（阴面：shen <= 0，permit_recruit 通过即可）。UCL 无 `teach` 块，不授常规武功；无 `no_teach`。绝招通过 LPC accept_ask / `teach_pfm` 授予：摘星式/剑转七星/风雨交加（各需 gongxian + shen 门控）。自身武功 14 项（见下表）。',
    ),
}

# ---------------------------------------------------------------------------
# Per-NPC absolute-skill grant entries (from JSON `teach_pfm` + LPC `accept_ask_body`).
# Keyed by LPC file. Each: (招式名, perform_id, 前置条件/门槛描述).
# ---------------------------------------------------------------------------
ABSOLUTE_SKILLS = {
    "murong/murongbo.c": [
        ("斗转星移", "can_perform/douzhuan-xingyi/yi", "douzhuan-xingyi>=160, zihui-xinfa>=180, force>=160, gongxian=900, shent<=-60000"),
        ("七星指穴", "can_perform/canhe-zhi/zhi", "canhe-zhi>=140, dodge>=140, force>=140, gongxian=600, shent<=-75000"),
        ("幽冥剑气", "can_perform/canhe-zhi/you", "canhe-zhi>=140, force>=150, gongxian=800, shent<=-80000"),
        ("金刚剑气", "can_perform/canhe-zhi/jin", "canhe-zhi>=160, force>=160, gongxian=1000, shent<=-95000"),
        ("参合剑气", "can_perform/canhe-zhi/canhe", "canhe-zhi>=160, force>=180, gongxian=1200, shent<=-130000"),
    ],
    "murong/murongfu.c": [
        ("摘星式", "can_perform/qixing-quan/zhai", "qixing-quan>=40, gongxian=140, shent<=-4000"),
        ("剑转七星", "can_perform/murong-jian/xing", "murong-jian>=40, gongxian=200, shent<=-6000"),
        ("风雨交加", "can_perform/longcheng-shendao/feng", "longcheng-shendao>=80, force>=90, gongxian=320, shent<=-9000"),
    ],
}

# ---------------------------------------------------------------------------
# Per-NPC inquiry topic descriptions (from JSON `teach_pfm` + LPC `accept_ask_body`).
# ---------------------------------------------------------------------------
INQUIRY_ENTRIES = {
    "murong/murongbo.c": [
        ("斗转星移", "→ `MASTER_D->teach_pfm` 授予 `can_perform/douzhuan-xingyi/yi`，「斗转星移」，douzhuan-xingyi>=160, zihui-xinfa>=180, force>=160, gongxian=900, shen<=-60000"),
        ("七星指穴", "→ `MASTER_D->teach_pfm` 授予 `can_perform/canhe-zhi/zhi`，「七星指穴」，canhe-zhi>=140, dodge>=140, force>=140, gongxian=600, shen<=-75000"),
        ("幽冥剑气", "→ `MASTER_D->teach_pfm` 授予 `can_perform/canhe-zhi/you`，「幽冥剑气」，canhe-zhi>=140, force>=150, gongxian=800, shen<=-80000"),
        ("金刚剑气", "→ `MASTER_D->teach_pfm` 授予 `can_perform/canhe-zhi/jin`，「金刚剑气」，canhe-zhi>=160, force>=160, gongxian=1000, shen<=-95000"),
        ("参合剑气", "→ `MASTER_D->teach_pfm` 授予 `can_perform/canhe-zhi/canhe`，「参合剑气」，canhe-zhi>=160, force>=180, gongxian=1200, shen<=-130000"),
        ("琥珀神环", "→ `MASTER_D->give_item` 授予「琥珀神环」（HUPO，独占），master_id=1，zihui-xinfa>=180, shen<=-50000"),
        ("历练/历炼/锻炼", "→ `QUEST_D->accept_ask` 开放历练任务，酌情奖励"),
    ],
    "murong/murongfu.c": [
        ("摘星式", "→ `MASTER_D->teach_pfm` 授予 `can_perform/qixing-quan/zhai`，「摘星式」，qixing-quan>=40, gongxian=140, shen<=-4000"),
        ("剑转七星", "→ `MASTER_D->teach_pfm` 授予 `can_perform/murong-jian/xing`，「剑转七星」，murong-jian>=40, gongxian=200, shen<=-6000"),
        ("风雨交加", "→ `MASTER_D->teach_pfm` 授予 `can_perform/longcheng-shendao/feng`，「风雨交加」，longcheng-shendao>=80, force>=90, gongxian=320, shen<=-9000"),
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
    e = murong[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]
    short_name = display_name.split(' (')[0]

    lines.append(f"### {sec_num} 慕容世家 (Murong Sect) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{short_name}")
    lines.append("**位置**：燕子坞（room ID 待 clone_lib.ucl 与 room 文件核对）")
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
    lines.append("- 无 `teach` 块（UCL 无独立 `characters` 块），不授常规武功。")
    lines.append("")
    lines.append(f"#### {short_name} (UCL 无独立 ID) 自身武功 (LPC `{fname}`)")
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
    lines.append("（通过 LPC `accept_ask` / `MASTER_D->teach_pfm` 授予，非 UCL `inquiries` 块）")
    lines.append("")
    for line in inquiry_lines(fname):
        lines.append(line)
    lines.append("---")
    lines.append("")

OUT.write_text(annotate_markdown("\n".join(lines)), encoding="utf-8")
print(f"Wrote {OUT} ({len(lines)} lines)")
