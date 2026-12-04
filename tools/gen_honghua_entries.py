#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1590: render 红花会 10 undocumented F_MASTER NPCs into doc-ready markdown (### 2.87-2.96).

Tables are emitted directly from tools/master_skills_raw.json (no hand transcription).
Narrative blocks (attempt_apprentice / ask_skill / recognize_apprentice) are hand-written
from LPC reads (chang1/chang2/jiang/luo/shi/wen/wuchen/yang/yu/zhao.c read in full).

JSON extraction gap: master_skills_raw.json reports "attempt_apprentice": null for 8 of the
10 honghua masters (only shi.c and yu.c bodies were captured). All 10 have custom
attempt_apprentice bodies per LPC source, so the recruit-gate narratives below are
hand-written from full LPC reads.

no_teach: JSON already carries correct values for chang1/chang2 (qingcheng-neigong) and
zhao (taiji-jian, taiji-quan) — no NO_TEACH_OVERRIDE needed.

wuchen (无尘道长) has NO dedicated characters block in clone_lib.ucl — referenced only via
coagents / allowed_master_ids / require_master_ids. Data-file line follows existing
"room ID 待 clone_lib.ucl 与 room 文件核对" pattern.
"""

import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
honghua = {e["file"]: e for e in RAW if e["family"] == "红花会"}
assert len(honghua) == 10, len(honghua)

OUT = Path("tools/honghua_entries_generated.md")

# ---------------------------------------------------------------------------
# ask_skill / inquiry -> (display name, pfm skill path) mapping for honghua
# ---------------------------------------------------------------------------
SKILL_FN_MAP = {
    "honghua/chang1.c": {
        "skill1": ("催魂掌", "heisha-zhang/cui"),
    },
    "honghua/luo.c": {
        "skill1": ("刀影重重", "hanwang-qingdao/ying"),
    },
    "honghua/wen.c": {
        "skill1": ("雷霆万钧", "benlei-zhang/lei"),
    },
    "honghua/wuchen.c": {
        "skill1": ("夺命连环", "lianhuan-mizongtui/lian"),
        "skill2": ("追魂夺命", "zhuihun-jian/zhui"),
        "skill3": ("诛天刹神", "zhuihun-jian/zhu"),
    },
    "honghua/zhao.c": {
        "bi": ("回龙璧", "— (ask_bi 物品授予，非武功授予)"),
        "skill1": ("掌藏龙", "huilong-bifa/cang"),
    },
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


def inquiry_lines(e):
    topics = e["inquiry_topics"] or []
    if not topics:
        return ["- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。", ""]
    out = []
    mapping = SKILL_FN_MAP.get(e["file"], {})
    n = 0
    for topic_name, fn in topics:
        if fn in mapping:
            display_name, pfm = mapping[fn]
            n += 1
            out.append(f"  {n}. `{display_name}` → `ask_{fn}()`（`{pfm}`）")
        else:
            n += 1
            out.append(f"  {n}. `{topic_name}` → `ask_{fn}()`")
    if not out:
        return ["- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。", ""]
    return out + [""]


# ---------------------------------------------------------------------------
# Hand-written attempt_apprentice narrative blocks (LPC-authoritative)
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    "honghua/chang1.c": (
        [
            "- LPC `chang1.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；",
            "  进一步要求：`shen>=5000`；`honghua-xinfa>=50`；满足后 `command(\"recruit \" + ob->query(\"id\"))` 收徒。",
        ],
        "> 常赫志为红花会五当家（gen=4），收徒门槛中等（shen>=5000，honghua-xinfa>=50，需先通过 `permit_recruit`）。",
    ),
    "honghua/chang2.c": (
        [
            "- LPC `chang2.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；",
            "  进一步要求：`shen>=-1000`；满足后 `command(\"recruit \" + ob->query(\"id\"))` 收徒。",
        ],
        "> 常伯志为红花会六当家（gen=4），收徒门槛低（shen>=-1000，需先通过 `permit_recruit`）。",
    ),
    "honghua/jiang.c": (
        [
            "- LPC `jiang.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；",
            "  进一步要求：`shen>=-1000`；满足后收徒。继承 `F_GUARDER`。",
        ],
        "> 蒋四根为红花会十三当家（gen=4），收徒门楼最低（shen>=-1000，需先通过 `permit_recruit`）。",
    ),
    "honghua/luo.c": (
        [
            "- LPC `luo.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；",
            "  进一步要求：`shen>=-1000`；满足后收徒。",
        ],
        "> 骆冰为红花会十一当家（gen=4，女性），收徒门楼最低（shen>=-1000，需先通过 `permit_recruit`）。",
    ),
    "honghua/shi.c": (
        [
            "- LPC `shi.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit`**，直接拒绝：",
            "  `command(\"hmm\")` + `command(\"say 你不收徒，你找其余当家的吧。\")`；不收任何徒弟。",
        ],
        "> 石双英为红花会十二当家（gen=4），不收徒弟。ex 端 `apprentice` 块应标记为不可收徒。",
    ),
    "honghua/wen.c": (
        [
            "- LPC `wen.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；",
            "  进一步要求：`shen>=10000`；`combat_exp>=150000`；`honghua-xinfa>=60`；满足后收徒。继承 `F_QUESTER`、`F_GUARDER`。",
        ],
        "> 文泰来为红花会四当家（gen=4），收徒门槛较高（shen>=10000，exp>=150000，honghua-xinfa>=60，需先通过 `permit_recruit`）。",
    ),
    "honghua/wuchen.c": (
        [
            "- LPC `wuchen.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；",
            "  进一步要求：`shen>=20000`；`combat_exp>=350000`；`honghua-xinfa>=80`；`sword>=80`；满足后收徒。继承 `F_COAGENT`。",
        ],
        "> 无尘道长为红花会二当家（gen=4，道士），收徒门槛高（shen>=20000，exp>=350000，honghua-xinfa>=80，sword>=80，需先通过 `permit_recruit`）。",
    ),
    "honghua/yang.c": (
        [
            "- LPC `yang.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；",
            "  进一步要求：`shen>=-1000`；满足后收徒。继承 `F_GUARDER`。",
        ],
        "> 杨成协为红花会八当家（gen=4），收徒门楼最低（shen>=-1000，需先通过 `permit_recruit`）。",
    ),
    "honghua/yu.c": (
        [
            "- LPC `yu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；",
            "  随后直接拒绝：`command(\"en\")` + `command(\"说 我不收徒，你找其余几位当家的好了。\")`；不收任何徒弟。",
        ],
        "> 余鱼同为红花会十四当家（gen=4，书生），不收徒弟（先通过 `permit_recruit` 再拒绝）。ex 端 `apprentice` 块应标记为不可收徒。",
    ),
    "honghua/zhao.c": (
        [
            "- LPC `zhao.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；",
            "  进一步要求：`shen>=15000`；`combat_exp>=200000`；`honghua-xinfa>=80`；满足后收徒。继承 `F_COAGENT`。",
        ],
        "> 赵半山为红花会三当家（gen=4），收徒门槛较高（shen>=15000，exp>=200000，honghua-xinfa>=80，需先通过 `permit_recruit`）。",
    ),
}

UCL_ID = {
    "honghua/chang1.c": "honghua_chang1",
    "honghua/chang2.c": "honghua_chang2",
    "honghua/jiang.c": "honghua_jiang",
    "honghua/luo.c": "honghua_luo",
    "honghua/shi.c": "honghua_shi",
    "honghua/wen.c": "honghua_wen",
    # wuchen: no dedicated characters block in clone_lib.ucl
    "honghua/yang.c": "honghua_yang",
    "honghua/yu.c": "honghua_yu",
    "honghua/zhao.c": "honghua_zhao",
}

SECTION_TITLES = {
    "honghua/chang1.c":  ("2.87", "常赫志 (Chang Hezhi)"),
    "honghua/chang2.c":  ("2.88", "常伯志 (Chang Bozhi)"),
    "honghua/jiang.c":   ("2.89", "蒋四根 (Jiang Sigen)"),
    "honghua/luo.c":     ("2.90", "骆冰 (Luo Bing)"),
    "honghua/shi.c":     ("2.91", "石双英 (Shi Shuangying)"),
    "honghua/wen.c":     ("2.92", "文泰来 (Wen Tailai)"),
    "honghua/wuchen.c":  ("2.93", "无尘道长 (Wu Chen Daozhang)"),
    "honghua/yang.c":    ("2.94", "杨成协 (Yang Chengxie)"),
    "honghua/yu.c":      ("2.95", "余鱼同 (Yu Yutong)"),
    "honghua/zhao.c":    ("2.96", "赵半山 (Zhao Banshan)"),
}

# LPC file order matches section order 2.87-2.96
FILE_ORDER = [
    "honghua/chang1.c",
    "honghua/chang2.c",
    "honghua/jiang.c",
    "honghua/luo.c",
    "honghua/shi.c",
    "honghua/wen.c",
    "honghua/wuchen.c",
    "honghua/yang.c",
    "honghua/yu.c",
    "honghua/zhao.c",
]

lines = []

for fname in FILE_ORDER:
    e = honghua[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块，仅 via `coagents`/`allowed_master_ids`/`require_master_ids` 引用，room ID 待 clone_lib.ucl 与 room 文件核对）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]

    lines.append(f"### {sec_num} 红花会 (Honghua Society) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{display_name.split(' (')[0]}")
    lines.append("**位置**：红花会（room ID 待 clone_lib.ucl 与 room 文件核对）")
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
    lines.append(
        f"- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，{len(e['set_skill'])} 项）。"
    )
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
