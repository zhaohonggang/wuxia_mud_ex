#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1613: render 五毒教 6 undocumented F_MASTER NPCs into doc-ready markdown (### 2.171-2.176).

全部 6 位五毒教 F_MASTER `attempt_apprentice` 非 null，均先调用 `permit_recruit(ob)`，再叠加自定义门控：
- shen ladder（负向上限，阴面门派，全部 shen_type=-1）
- min_exp（何铁手 350000、齐云敖 150000，其余无）
- min_skills（wudu_xinfa + wudu_qishu，AND 门，其余无）
- reject_master_name = "何铁手"（已拜师教主者拒绝）
UCL `apprentice`：`permit_recruit = true`，`gate_order = "lpc_wudu"`，`family = "五毒教"`。
全部 `teach_pfm = []`，`accept_ask_body = null`，无 `teach` 块（不授常规武功，仅 via inquiry 绝招授予）。

Tables for `set_skill` (自身武功) are emitted directly from tools/master_skills_raw.json。
`teach_skills` 来源 `clone_lib.ucl` `teach` 块——全部 6 位无 teach 块，记为「不授常规武功」。
`inquiry` 条目来源 `clone_lib.ucl` `inquiries` 块 + JSON `inquiry_topics`。
"""

import json
import re
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
wudu = {e["file"]: e for e in RAW if e["family"] == "五毒教" and e["file"].startswith("wudu/")}
assert len(wudu) == 6, len(wudu)

FILE_ORDER = [
    "wudu/cenqisi.c",
    "wudu/daoshi.c",
    "wudu/hetieshou.c",
    "wudu/jiaotou.c",
    "wudu/panxiuda.c",
    "wudu/qiyunao.c",
]
for f in FILE_ORDER:
    assert f in wudu, f

OUT = Path("tools/wudu_entries_generated.md")

# ---------------------------------------------------------------------------
# UCL character IDs
# ---------------------------------------------------------------------------
UCL_ID = {
    "wudu/cenqisi.c": "wudu_cenqisi",
    "wudu/daoshi.c": "wudu_daoshi",
    "wudu/hetieshou.c": "wudu_hetieshou",
    "wudu/jiaotou.c": "wudu_jiaotou",
    "wudu/panxiuda.c": "wudu_panxiuda",
    "wudu/qiyunao.c": "wudu_qiyunao",
}

SECTION_TITLES = {
    "wudu/cenqisi.c":     ("2.171", "岑其斯 (Cen Qisi)"),
    "wudu/daoshi.c":      ("2.172", "游方道人 (Youfang Daoren)"),
    "wudu/hetieshou.c":   ("2.173", "何铁手 (He Tieshou)"),
    "wudu/jiaotou.c":     ("2.174", "沙千里 (Sha Qianli)"),
    "wudu/panxiuda.c":    ("2.175", "潘秀达 (Pan Xiuda)"),
    "wudu/qiyunao.c":     ("2.176", "齐云敖 (Qi Yun'ao)"),
}

# ---------------------------------------------------------------------------
# UCL `no_teach` 块。Keyed by UCL character ID. Each: (武功, 说明)
# ---------------------------------------------------------------------------
UCL_NO_TEACH = {
    "wudu_qiyunao": [
        ("xiuluo_yinshagong",
         "修罗阴煞功乃本门镇派神功，齐云敖不轻易传授。"),
        ("ruanhong_zhusuo",
         "软红蛛索乃何铁手亲传，齐云敖不传。"),
    ],
}

# ---------------------------------------------------------------------------
# Hand-written recruitment narrative blocks (LPC + UCL `apprentice` authoritative).
# All: `attempt_apprentice` 非 null，先 `permit_recruit(ob)`，再叠加 shen/exp/skill 门控。
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    'wudu/cenqisi.c': (
        [
            '- LPC `cenqisi.c` `attempt_apprentice`：先 `if (! permit_recruit(ob)) return;`，再按 shen > -5000 拒绝（说「做我五毒教弟子必须心狠手辣。」），再按 wudu-xinfa < 40 / wudu-qishu < 30 拒绝，达标后 nod/recruit。',
            '  UCL `apprentice` 块：`family = "五毒教"`，`gate_order = "lpc_wudu"`，`permit_recruit = true`，`reject_master_name = "何铁手"`。',
            '  shen 门：shen > -5000 拒。技能门：wudu_xinfa >= 40 且 wudu_qishu >= 30（AND 门）。',
            '  门神：permit_recruit 先行，再 shen > -5000 拒，再 wudu_xinfa/wudu_qishu AND 门，达标后 recruit，授 title「五毒教护法」。',
        ],
        '> 岑其斯为五毒教护法（gen ?, 男性，shen_type=-1 阴派，title「五毒教护法」，`create_family("五毒教")`，LPC/UCL 均位于 `kungfu/class/wudu/`）。门控：permit_recruit → shen <= -5000 → wudu_xinfa>=40 && wudu_qishu>=30 → recruit。无 `teach` 块，不授常规武功。',
    ),
    'wudu/daoshi.c': (
        [
            '- LPC `daoshi.c` `attempt_apprentice`：先 `if (! permit_recruit(ob)) return;`，再按 shen > 0 拒绝（说「我教弟子贵在随心所欲，不收伪君子。」），达标后 recruit，设 title「五毒教教众」。',
            '  UCL `apprentice` 块：`family = "五毒教"`，`gate_order = "lpc_wudu"`，`permit_recruit = true`，`recruit_title = "五毒教教众"`，`reject_master_name = "何铁手"`。',
            '  shen 门：shen > 0 拒。无 min_exp、无 min_skills 数值门控。',
            '  门神：permit_recruit 先行，再 shen <= 0 → recruit，授 title「五毒教教众」。',
        ],
        '> 游方道人为五毒教教众（gen ?, 男性，shen_type=-1 阴派，title「五毒教教众」，`create_family("五毒教")`，LPC/UCL 均位于 `kungfu/class/wudu/`）。门控：permit_recruit → shen <= 0 → recruit。无 `teach` 块，不授常规武功。',
    ),
    'wudu/hetieshou.c': (
        [
            '- LPC `hetieshou.c` `attempt_apprentice`：先 `if (! permit_recruit(ob)) return;`，再按 shen > -1000 拒（说「我越看你越象六扇门派来的卧底。」），再按 shen > -50000 拒（说「像你这样心慈手软的人是干不成大事的！」），再按 exp < 350000 拒，再按 wudu-xinfa < 120 / wudu-qishu < 120 拒，达标后 recruit，设 title「五毒教长老」。',
            '  UCL `apprentice` 块：`family = "五毒教"`，`gate_order = "lpc_wudu"`，`permit_recruit = true`，`min_exp = 350000`，`recruit_title = "五毒教长老"`，`reject_master_name = "何铁手"`，`min_skills = { wudu_xinfa: 120, wudu_qishu: 120 }`（AND 门）。',
            '  shen 门：两级 ladder，shen > -1000 拒，shen > -50000 拒。exp 门：>= 350000。技能门：wudu_xinfa>=120 且 wudu_qishu>=120。',
            '  门神：permit_recruit 先行，再 shen ladder（-1000，-50000），再 min_exp 350000，再 min_skills AND 门，达标后 recruit，授 title「五毒教长老」。',
        ],
        '> 何铁手为五毒教教主（gen ?, 女性，shen_type=-1 阴派，title「五毒教教主」，`create_family("五毒教")`，LPC/UCL 均位于 `kungfu/class/wudu/`）。门控：permit_recruit → shen ladder(-1000/-50000) → exp>=350000 → wudu_xinfa>=120 && wudu_qishu>=120 → recruit。无 `teach` 块，不授常规武功；via `inquiry` 授予金蜈钩/软红蛛索/含沙射影/盘鹰诀/搏虎诀/锁龙诀/金钩夺魄/无影针/千蛛万毒手 等绝招，及 give_item 毒经下篇。',
    ),
    'wudu/jiaotou.c': (
        [
            '- LPC `jiaotou.c` `attempt_apprentice`：先 `if (! permit_recruit(ob)) return;`，再按 shen > -1000 拒绝（说「我教弟子贵在随心所欲，不收伪君子」），达标后 recruit，设 title「五毒教护法弟子」。',
            '  UCL `apprentice` 块：`family = "五毒教"`，`gate_order = "lpc_wudu"`，`permit_recruit = true`，`recruit_title = "五毒教护法弟子"`，`reject_master_name = "何铁手"`。',
            '  shen 门：shen > -1000 拒。无 min_exp、无 min_skills 数值门控。',
            '  门神：permit_recruit 先行，再 shen <= -1000 → recruit，授 title「五毒教护法弟子」。',
        ],
        '> 沙千里为五毒教护法弟子（gen ?, 男性，shen_type=-1 阴派，title「五毒教护法弟子」，`create_family("五毒教")`，LPC/UCL 均位于 `kungfu/class/wudu/`）。门控：permit_recruit → shen <= -1000 → recruit。无 `teach` 块，不授常规武功。',
    ),
    'wudu/panxiuda.c': (
        [
            '- LPC `panxiuda.c` `attempt_apprentice`：先 `if (! permit_recruit(ob)) return;`，再按 shen > -5000 拒绝（说「做我五毒教弟子必须心狠手辣。」），再按 wudu-xinfa < 40 / wudu-qishu < 30 拒绝，达标后 smile/说不错/recruit。',
            '  UCL `apprentice` 块：`family = "五毒教"`，`gate_order = "lpc_wudu"`，`permit_recruit = true`，`reject_master_name = "何铁手"`，`min_skills = { wudu_xinfa: 40, wudu_qishu: 30 }`（AND 门）。',
            '  shen 门：shen > -5000 拒。技能门：wudu_xinfa >= 40 且 wudu_qishu >= 30（AND 门）。',
            '  门神：permit_recruit 先行，再 shen > -5000 拒，再 wudu_xinfa/wudu_qishu AND 门，达标后 recruit。',
        ],
        '> 潘秀达为五毒教护法（gen ?, 男性，shen_type=-1 阴派，title「五毒教护法」，`create_family("五毒教")`，LPC/UCL 均位于 `kungfu/class/wudu/`）。门控：permit_recruit → shen <= -5000 → wudu_xinfa>=40 && wudu_qishu>=30 → recruit。无 `teach` 块，不授常规武功。',
    ),
    'wudu/qiyunao.c': (
        [
            '- LPC `qiyunao.c` `attempt_apprentice`：先 `if (! permit_recruit(ob)) return;`，再按 shen > -1000 拒（说「我越看你越象六扇门派来的卧底。」），再按 shen > -15000 拒（说「你心慈手软，我是不会收你的！」），再按 exp < 150000 拒，再按 wudu-xinfa < 80 / wudu-qishu < 80 拒，达标后 nod/说不错/recruit，设 title「五毒教护法」。',
            '  UCL `apprentice` 块：`family = "五毒教"`，`gate_order = "lpc_wudu"`，`permit_recruit = true`，`min_exp = 150000`，`recruit_title = "五毒教护法"`，`reject_master_name = "何铁手"`，`min_skills = { wudu_xinfa: 80, wudu_qishu: 80 }`（AND 门）。',
            '  shen 门：两级 ladder，shen > -1000 拒，shen > -15000 拒。exp 门：>= 150000。技能门：wudu_xinfa>=80 且 wudu_qishu>=80。',
            '  门神：permit_recruit 先行，再 shen ladder（-1000/-15000），再 min_exp 150000，再 min_skills AND 门，达标后 recruit，授 title「五毒教护法」。',
        ],
        '> 齐云敖为五毒教长老（gen ?, 男性，shen_type=-1 阴派，title「五毒教长老」，`create_family("五毒教")`，LPC/UCL 均位于 `kungfu/class/wudu/`）。门控：permit_recruit → shen ladder(-1000/-15000) → exp>=150000 → wudu_xinfa>=80 && wudu_qishu>=80 → recruit。无 `teach` 块，不授常规武功；via `inquiry` 授予腾蛇诀/毒蟾掌/夺命连环 等绝招。',
    ),
}

# ---------------------------------------------------------------------------
# Per-NPC inquiry topic descriptions (from UCL `inquiries` + JSON `inquiry_topics`).
# teach_pfm 为 []，accept_ask_body 为 null 于全部 6 位。
# ---------------------------------------------------------------------------
INQUIRY_ENTRIES = {
    "wudu/cenqisi.c": [],
    "wudu/daoshi.c": [
        ("五毒教", '→ 纯文本回答（UCL `inquiries` key "五毒教"，`kind = "me"`，指自身门派介绍）。'),
        ("回去", '→ 纯文本回答（UCL `inquiries` key "回去"，`kind = "me"`）。'),
        ("回教", '→ 纯文本回答（UCL `inquiries` key "回教"，`kind = "me"`）。'),
        ("回五毒教", '→ 纯文本回答（UCL `inquiries` key "回五毒教"，`kind = "me"`）。'),
    ],
    "wudu/hetieshou.c": [
        ("金蜈钩", '→ UCL `inquiries` 绝招授予路径（JSON inquiry_topics `gou`），LPC `ask_gou`：武器授予，持有者状态机/score 读档属 §5 GAP。'),
        ("软红蛛索", '→ UCL `inquiries` 绝招授予路径（JSON inquiry_topics `suo`），LPC `ask_suo`：武器授予，持有者状态机/score 读档属 §5 GAP。'),
        ("含沙射影", '→ UCL `inquiries` 绝招授予路径（JSON inquiry_topics `she`），LPC `ask_she`：绝招授予。'),
        ("下篇", '→ UCL `inquiries` `give_item` 授予 `wudu:dujing3`（毒经下篇），`family = "五毒教"`，`max_shen = -30000`，`min_combat_exp = 150000`，`max_skill_levels = { wudu_qishu = 149 }`，`unique = true`，`owner_check = true`。'),
        ("盘鹰诀", '→ UCL `inquiries` `sect_master_grant` 授予（JSON inquiry_topics `skill1`），LPC `ask_skill1`：绝招授予。'),
        ("搏虎诀", '→ UCL `inquiries` `sect_master_grant` 授予（JSON inquiry_topics `skill2`），LPC `ask_skill2`：绝招授予。'),
        ("锁龙诀", '→ UCL `inquiries` `sect_master_grant` 授予（JSON inquiry_topics `skill3`），LPC `ask_skill3`：绝招授予。'),
        ("金钩夺魄", '→ UCL `inquiries` `sect_master_grant` 授予（JSON inquiry_topics `skill4`），LPC `ask_skill4`：绝招授予。'),
        ("无影针", '→ UCL `inquiries` `sect_master_grant` 授予（JSON inquiry_topics `skill5`），LPC `ask_skill5`：绝招授予。'),
        ("千蛛万毒手", '→ UCL `inquiries` `sect_master_grant` 授予（JSON inquiry_topics `skill6`），LPC `ask_skill6`：绝招授予。'),
    ],
    "wudu/jiaotou.c": [],
    "wudu/panxiuda.c": [],
    "wudu/qiyunao.c": [
        ("中篇", '→ 纯文本回答（UCL `inquiries` key "中篇"，`kind = "me"`，unimplemented）。'),
        ("毒经中篇", '→ 纯文本回答（UCL `inquiries` key "毒经中篇"，`kind = "me"`，unimplemented）。'),
        ("腾蛇诀", '→ UCL `inquiries` `sect_master_grant` 授予（JSON inquiry_topics `skill1`），LPC `ask_skill1`：绝招授予。'),
        ("毒蟾掌", '→ UCL `inquiries` `sect_master_grant` 授予（JSON inquiry_topics `skill2`），LPC `ask_skill2`：绝招授予。'),
        ("夺命连环", '→ UCL `inquiries` `sect_master_grant` 授予（JSON inquiry_topics `skill3`），LPC `ask_skill3`：绝招授予。'),
    ],
}


def skill_table(e, label):
    rows = [f"| {label} |", "|------|------|"]
    for s in e["set_skill"]:
        rows.append(f"| {s['skill']} | {s['level']} |")
    return "\n".join(rows)


def teach_table(ucl_id):
    # 全部 6 位无 teach 块
    return ["- 无 `teach` 块，不授常规武功（仅 via `inquiry` 绝招授予）。", ""]


def no_teach_lines(ucl_id, e):
    json_skills = set(e["no_teach"])
    ucl = UCL_NO_TEACH.get(ucl_id, [])
    ucl_skill_names = {sk for sk, _ in ucl}
    out = []
    for sk, desc in ucl:
        out.append(f'- `{sk}` — UCL `no_teach`：{desc}')
    for sk in sorted(json_skills):
        if sk not in ucl_skill_names:
            out.append(f'- `{sk}` — JSON `no_teach` 数组项，逐字拒绝。')
    if not json_skills and not ucl:
        out.append("- 无 `no_teach`（JSON 与 UCL 均无屏蔽武功）。")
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
    e = wudu[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]
    short_name = display_name.split(' (')[0]

    lines.append(f"### {sec_num} 五毒教 (Wudu Sect) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{short_name}")
    lines.append("**位置**：五毒教/万毒窟（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/wudu/`）")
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
    lines.append("- `teach_pfm` 为 []，`accept_ask_body` 为 null。")
    lines.append("")
    for line in inquiry_lines(fname):
        lines.append(line)
    lines.append("---")
    lines.append("")

OUT.write_text(annotate_markdown("\n".join(lines)), encoding="utf-8")
print(f"Wrote {OUT} ({len(lines)} lines)")
