#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1603: render 灵鹫宫 3 undocumented F_MASTER NPCs into doc-ready markdown (### 2.145-2.147).

All 3 have custom LPC `attempt_apprentice` (non-null): `permit_recruit(ob)` first, then gender
limit (only 女性), then lingjiu-xinfa numeric gate, then `recruit` + set class=dancer.
UCL `apprentice` 块: `permit_recruit=true`, `family="灵鹫宫"`, `gender="女性"`,
`gender_deny="走开，灵鹫宫素来不收男徒。"`, `min_skills={lingjiu_xinfa: 25/30/40}`.

Tables for `set_skill` (自身武功) are emitted directly from tools/master_skills_raw.json.
`teach_skills` for all 3 NPCs are sourced from `data/world/clone_lib.ucl` `teach` 块 (verified against UCL reads):
- lingjiu_cheng (程青霜): 11 teach_skills, family="灵鹫宫", all gongxian=0; no no_teach; lingjiu_xinfa>=25
- lingjiu_fumingyi (符敏仪): 11 teach_skills, family="灵鹫宫", all gongxian=0; no no_teach; lingjiu_xinfa>=30
- lingjiu_shisao (石嫂): 11 teach_skills, family="灵鹫宫", all gongxian=0; no no_teach; lingjiu_xinfa>=40
绝招: JSON `teach_pfm` 为 []; `inquiry_topics` 为 []; UCL 无 `inquiries` 块。
"""
import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
lingjiu = {e["file"]: e for e in RAW if e["family"] == "灵鹫宫" and e["file"].startswith("lingjiu/")}
assert len(lingjiu) == 3, len(lingjiu)

FILE_ORDER = [
    "lingjiu/cheng.c",
    "lingjiu/fumingyi.c",
    "lingjiu/shisao.c",
]
for f in FILE_ORDER:
    assert f in lingjiu, f

OUT = Path("tools/lingjiu_entries_generated.md")

# ---------------------------------------------------------------------------
# UCL `teach.teach_skills` (verified against UCL reads). gongxian=0 for all.
# Keyed by UCL character ID. Each: (武功, 可教上限, 消费贡献度)
# ---------------------------------------------------------------------------
TEACH_SKILLS = {
    "lingjiu_cheng": [
        ("force", 120, 0), ("lingjiu_xinfa", 120, 0), ("dodge", 120, 0), ("yueying_wubu", 120, 0),
        ("parry", 120, 0), ("strike", 120, 0), ("piaomiao_zhang", 120, 0), ("sword", 140, 0),
        ("tianyu_qijian", 140, 0), ("literate", 150, 0), ("martial_cognize", 100, 0),
    ],
    "lingjiu_fumingyi": [
        ("force", 140, 0), ("lingjiu_xinfa", 140, 0), ("dodge", 160, 0), ("yueying_wubu", 160, 0),
        ("parry", 140, 0), ("strike", 120, 0), ("piaomiao_zhang", 120, 0), ("sword", 140, 0),
        ("tianyu_qijian", 140, 0), ("literate", 180, 0), ("martial_cognize", 120, 0),
    ],
    "lingjiu_shisao": [
        ("force", 140, 0), ("lingjiu_xinfa", 140, 0), ("dodge", 160, 0), ("yueying_wubu", 160, 0),
        ("parry", 140, 0), ("strike", 140, 0), ("piaomiao_zhang", 140, 0), ("sword", 160, 0),
        ("tianyu_qijian", 160, 0), ("literate", 180, 0), ("martial_cognize", 120, 0),
    ],
}

# UCL character IDs
UCL_ID = {
    "lingjiu/cheng.c": "lingjiu_cheng",
    "lingjiu/fumingyi.c": "lingjiu_fumingyi",
    "lingjiu/shisao.c": "lingjiu_shisao",
}

SECTION_TITLES = {
    "lingjiu/cheng.c":   ("2.145", "程青霜 (Cheng Qingshuang)"),
    "lingjiu/fumingyi.c": ("2.146", "符敏仪 (Fu Minyi)"),
    "lingjiu/shisao.c":   ("2.147", "石嫂 (Shi Sao)"),
}

# ---------------------------------------------------------------------------
# Hand-written recruitment narrative blocks (LPC + UCL authoritative)
# All 3: custom LPC `attempt_apprentice` (non-null) = permit_recruit 先行 -> 女性限制 ->
# lingjiu-xinfa 数值门 -> recruit + 设 class=dancer。
# UCL `apprentice` 块: permit_recruit=true, family="灵鹫宫", gender="女性",
# gender_deny="走开，灵鹫宫素来不收男徒。", min_skills={lingjiu_xinfa: N}。
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    'lingjiu/cheng.c': (
        [
            '- LPC `lingjiu/cheng.c` 自定义 `attempt_apprentice`（非 null）：先 `permit_recruit(ob)`，失败直接 return；再检查 gender=="男性"（拒，“走开，灵鹫宫素来不收男徒。”）、gender!="女性"（拒，“灵鹫宫又不是皇宫，你一个太监跑来做甚？”）、lingjiu-xinfa < 25（拒，“你把本门的心法炼好了再来找我。”），达标后 `nod2`、`say` 同意、`recruit`，并将 class 设为 dancer。',
            '  UCL `apprentice` 块：`permit_recruit=true`，`family="灵鹫宫"`，`gender="女性"`，`gender_deny="走开，灵鹫宫素来不收男徒。"`，`min_skills={lingjiu_xinfa:25}`（AND 门，本门心法 ≥25），`accept_msg` 为收徒同意文案。',
            '  门神：江湖经验通过 permit_recruit 校验；仅限女性；灵鹫心法 lingjiu-xinfa ≥ 25。收徒后继承 class=dancer。',
        ],
        '> 程青霜为灵鹫宫 gen=3 副首领（dancer，女性）。**收徒**（`permit_recruit=true`，仅限女性，`lingjiu_xinfa>=25`；收徒后 class=dancer）。UCL 有 `teach` 块（11 项武功，gongxian=0，family="灵鹫宫"），无 `no_teach`，无 `ask_*`/`inquiry` 绝招授予。',
    ),
    'lingjiu/fumingyi.c': (
        [
            '- LPC `lingjiu/fumingyi.c` 自定义 `attempt_apprentice`（非 null）：先 `permit_recruit(ob)`，失败直接 return；再检查 gender=="男性"（拒）、gender!="女性"（拒）、lingjiu-xinfa < 30（拒），达标后 `nod2`、`say` 同意、`recruit`，并将 class 设为 dancer。',
            '  UCL `apprentice` 块：`permit_recruit=true`，`family="灵鹫宫"`，`gender="女性"`，`gender_deny="走开，灵鹫宫素来不收男徒。"`，`min_skills={lingjiu_xinfa:30}`（AND 门，本门心法 ≥30）。',
            '  门神：江湖经验通过 permit_recruit 校验；仅限女性；灵鹫心法 lingjiu-xinfa ≥ 30。收徒后继承 class=dancer。',
        ],
        '> 符敏仪为灵鹫宫 gen=2 首领（dancer，女性）。**收徒**（`permit_recruit=true`，仅限女性，`lingjiu_xinfa>=30`；收徒后 class=dancer）。UCL 有 `teach` 块（11 项武功，gongxian=0，family="灵鹫宫"），无 `no_teach`，无 `ask_*`/`inquiry` 绝招授予。',
    ),
    'lingjiu/shisao.c': (
        [
            '- LPC `lingjiu/shisao.c` 自定义 `attempt_apprentice`（非 null）：先 `permit_recruit(ob)`，失败直接 return；再检查 gender=="男性"（拒）、gender!="女性"（拒）、lingjiu-xinfa < 40（拒），达标后 `nod2`、`say` 同意、`recruit`，并将 class 设为 dancer。',
            '  UCL `apprentice` 块：`permit_recruit=true`，`family="灵鹫宫"`，`gender="女性"`，`gender_deny="走开，灵鹫宫素来不收男徒。"`，`min_skills={lingjiu_xinfa:40}`（AND 门，本门心法 ≥40）。',
            '  门神：江湖经验通过 permit_recruit 校验；仅限女性；灵鹫心法 lingjiu-xinfa ≥ 40。收徒后继承 class=dancer。',
        ],
        '> 石嫂为灵鹫宫 gen=2 首领（dancer，女性）。**收徒**（`permit_recruit=true`，仅限女性，`lingjiu_xinfa>=40`；收徒后 class=dancer）。UCL 有 `teach` 块（11 项武功，gongxian=0，family="灵鹫宫"），无 `no_teach`，无 `ask_*`/`inquiry` 绝招授予。',
    ),
}

# ---------------------------------------------------------------------------
# Per-NPC inquiry topic descriptions (from UCL `inquiries` + JSON `teach_pfm`).
# Keyed by LPC file. teach_pfm 为 []，inquiry_topics 为 []，UCL 无 inquiries 块。
# ---------------------------------------------------------------------------
INQUIRY_ENTRIES = {
    "lingjiu/cheng.c": [],
    "lingjiu/fumingyi.c": [],
    "lingjiu/shisao.c": [],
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
    e = lingjiu[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]
    short_name = display_name.split(' (')[0]

    lines.append(f"### {sec_num} 灵鹫宫 (Lingjiu Sect) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{short_name}")
    lines.append("**位置**：灵鹫宫（room ID 待 clone_lib.ucl 与 room 文件核对）")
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
